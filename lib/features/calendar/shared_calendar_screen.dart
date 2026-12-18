import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../integration/item_links_button.dart';
import '../integration/shared_item_link.dart';
import '../../core/l10n/onlytwo_localization.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'anniversary_picker.dart';
import 'calendar_notifications.dart';
import 'shared_calendar_event.dart';

String _dateLabel(BuildContext context, DateTime day) =>
    MaterialLocalizations.of(context).formatFullDate(day);

enum _EventAction { edit, delete, reminder }

enum _CalendarMode {
  month('Mes', 'Mes anterior', 'Mes siguiente'),
  week('Semana', 'Semana anterior', 'Semana siguiente'),
  day('Día', 'Día anterior', 'Día siguiente'),
  agenda('Agenda', 'Mes anterior', 'Mes siguiente');

  const _CalendarMode(this.label, this.previous, this.next);

  final String label;
  final String previous;
  final String next;
}

typedef _CalendarView = ({
  bool active,
  List<SharedCalendarEvent> events,
  int pending,
});

class SharedCalendarScreen extends StatefulWidget {
  const SharedCalendarScreen({
    super.key,
    required this.repository,
    this.clock = DateTime.now,
    this.automaticSync = false,
    this.reminders,
    this.initialDay,
    this.focusedId,
  });

  final PairingRepository repository;
  final bool automaticSync;
  final CalendarNotifications? reminders;
  final DateTime? initialDay;
  final String? focusedId;
  final DateTime Function() clock;

  @override
  State<SharedCalendarScreen> createState() => _SharedCalendarScreenState();
}

class _SharedCalendarScreenState extends State<SharedCalendarScreen>
    with RelationshipUpdates<SharedCalendarScreen> {
  late DateTime _selected = CalendarDetails.civilDay(
    widget.initialDay ?? widget.clock().toLocal(),
  );
  DateTime get _month => DateTime.utc(_selected.year, _selected.month);
  late _CalendarMode _mode = widget.initialDay == null
      ? _CalendarMode.month
      : _CalendarMode.day;
  late Future<_CalendarView> _calendar = widget.repository.loadCalendar();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    watchRelationship(widget.repository, _refresh);
  }

  Future<void> _refresh() async {
    final future = widget.repository.loadCalendar();
    setState(() {
      _calendar = future;
    });
    try {
      await future;
    } catch (_) {
      // The calendar displays the load error.
    }
  }

  Future<void> _edit([SharedCalendarEvent? event]) async {
    final result = await showDialog<CalendarDetails>(
      context: context,
      builder: (context) => _EventDialog(
        day: event?.details.day ?? _selected,
        title: event?.details.title,
      ),
    );
    if (result == null || !mounted) return;
    await _change(() async {
      await widget.repository.saveCalendarEvent(
        result.day,
        result.title,
        id: event?.id,
      );
      if (mounted) {
        setState(() {
          _selected = result.day;
        });
      }
    });
  }

  Future<void> _anniversary(SharedCalendarEvent? event) async {
    final picked = await pickAnniversaryDate(
      context,
      event?.details.day ?? _selected,
    );
    if (picked == null || !mounted) return;
    await _change(() async {
      await widget.repository.saveAnniversary(picked);
      if (mounted) {
        setState(() {
          _selected = CalendarDetails.civilDay(picked);
        });
      }
    });
  }

  Future<void> _delete(SharedCalendarEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Eliminar esta cita?'),
        content: Text(event.details.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const CopyText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const CopyText('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _change(() => widget.repository.deleteCalendarEvent(event.id));
    }
  }

  Future<void> _change(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
    });
    try {
      await action();
      if (mounted) await _refresh();
    } on TransportException catch (error) {
      if (mounted) _showError(error.message);
    } catch (_) {
      if (mounted) _showError('No se pudo guardar el cambio.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  void _showError(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: CopyText(message)));

  void _movePeriod(int offset) {
    final next = switch (_mode) {
      _CalendarMode.month ||
      _CalendarMode.agenda => DateTime.utc(_month.year, _month.month + offset),
      _CalendarMode.week => _selected.add(Duration(days: 7 * offset)),
      _CalendarMode.day => _selected.add(Duration(days: offset)),
    };
    if (next.year < 1 || next.year > 9999) return;
    _selectDay(next);
  }

  void _selectDay(DateTime day) => setState(() => _selected = day);

  Future<void> _reminder(SharedCalendarEvent event) async {
    final reminders = widget.reminders!;
    try {
      final current = await reminders.time(event);
      if (!mounted) return;
      if (current != null) {
        final change = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const CopyText('Recordatorio local'),
            content: Text(TimeOfDay.fromDateTime(current).format(context)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const CopyText('Quitar recordatorio'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const CopyText('Cambiar hora'),
              ),
            ],
          ),
        );
        if (!mounted || change == null) return;
        if (!change) {
          await reminders.cancel(event);
          if (mounted) _showError('Recordatorio eliminado.');
          return;
        }
      }
      final picked = await showTimePicker(
        context: context,
        initialTime: current == null
            ? TimeOfDay.now()
            : TimeOfDay.fromDateTime(current),
        helpText: tr(context, 'Hora del recordatorio'),
      );
      if (!mounted || picked == null) return;
      final day = event.details.day;
      await reminders.schedule(
        event,
        DateTime(day.year, day.month, day.day, picked.hour, picked.minute),
        english: Localizations.localeOf(context).languageCode == 'en',
      );
      if (mounted) _showError('Recordatorio programado en este móvil.');
    } on TransportException catch (error) {
      if (mounted) _showError(error.message);
    } on MissingPluginException {
      if (mounted) {
        _showError(
          'Los recordatorios no están disponibles en esta instalación.',
        );
      }
    } catch (_) {
      if (mounted) _showError('No se pudo guardar el recordatorio.');
    }
  }

  Widget _eventTile(BuildContext context, SharedCalendarEvent event) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          event.isAnniversary ? Icons.favorite_border : Icons.event_outlined,
        ),
        title: Text(
          event.isAnniversary
              ? tr(context, 'Aniversario')
              : event.details.title,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ItemLinksButton(
              repository: widget.repository,
              item: (
                ref: (kind: SharedItemKind.calendar, id: event.id),
                title: event.details.title,
              ),
            ),
            event.isAnniversary
                ? IconButton(
                    onPressed: _busy ? null : () => _anniversary(event),
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: tr(context, 'Editar aniversario'),
                  )
                : PopupMenuButton<_EventAction>(
                    tooltip: tr(context, 'Opciones de {titulo}', {
                      'titulo': event.details.title,
                    }),
                    enabled: !_busy,
                    onSelected: (action) => switch (action) {
                      _EventAction.edit => _edit(event),
                      _EventAction.delete => _delete(event),
                      _EventAction.reminder => _reminder(event),
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: _EventAction.edit,
                        child: CopyText('Editar'),
                      ),
                      if (widget.reminders != null)
                        const PopupMenuItem(
                          value: _EventAction.reminder,
                          child: CopyText('Recordatorio local'),
                        ),
                      const PopupMenuItem(
                        value: _EventAction.delete,
                        child: CopyText('Eliminar'),
                      ),
                    ],
                  ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Calendario compartido'),
      actions: const [HelpButton(HelpTopic.calendar)],
    ),
    body: SafeArea(
      child: FutureBuilder<_CalendarView>(
        future: _calendar,
        builder: (context, snapshot) {
          final calendar = snapshot.data;
          if (snapshot.connectionState == ConnectionState.waiting &&
              calendar == null) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError || calendar == null) {
            return Center(
              child: OutlinedButton(
                onPressed: _refresh,
                child: const CopyText('Reintentar cargar calendario'),
              ),
            );
          }
          if (!calendar.active) {
            return const Center(
              child: CopyText('Vincula los móviles para usar el calendario.'),
            );
          }
          final anniversary = calendar.events
              .where((event) => event.isAnniversary)
              .firstOrNull;
          final locale = MaterialLocalizations.of(context);
          final offset =
              (_selected.weekday % 7 - locale.firstDayOfWeekIndex + 7) % 7;
          final weekStart = _selected.subtract(Duration(days: offset));
          final weekEnd = weekStart.add(const Duration(days: 6));
          final monthEnd = DateTime.utc(_month.year, _month.month + 1, 0);
          final (start, end) = switch (_mode) {
            _CalendarMode.month || _CalendarMode.agenda => (_month, monthEnd),
            _CalendarMode.week => (weekStart, weekEnd),
            _CalendarMode.day => (_selected, _selected),
          };
          final eventsByDay = <DateTime, List<SharedCalendarEvent>>{};
          for (var year = start.year; year <= end.year; year++) {
            for (final event in calendar.events) {
              if (widget.focusedId != null && widget.focusedId != event.id) {
                continue;
              }
              final day = event.dayIn(year);
              if (day == null || day.isBefore(start) || day.isAfter(end)) {
                continue;
              }
              (eventsByDay[day] ??= []).add(event);
            }
          }
          final agendaDays = switch (_mode) {
            _CalendarMode.month || _CalendarMode.day => [_selected],
            _CalendarMode.week ||
            _CalendarMode.agenda => eventsByDay.keys.toList()..sort(),
          };
          final markers = <DateTime, Set<bool>>{
            for (final entry in eventsByDay.entries)
              entry.key: entry.value
                  .map((event) => event.isAnniversary)
                  .toSet(),
          };
          final periodTitle = switch (_mode) {
            _CalendarMode.month ||
            _CalendarMode.agenda => locale.formatMonthYear(_month),
            _CalendarMode.week =>
              '${locale.formatShortDate(weekStart)} – ${locale.formatShortDate(weekEnd)}',
            _CalendarMode.day => _dateLabel(context, _selected),
          };
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final mode in _CalendarMode.values)
                      ChoiceChip(
                        label: CopyText(mode.label),
                        selected: _mode == mode,
                        onSelected: (_) => setState(() => _mode = mode),
                      ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: tr(context, _mode.previous),
                      onPressed: () => _movePeriod(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        periodTitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: tr(context, _mode.next),
                      onPressed: () => _movePeriod(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                if (_mode == _CalendarMode.month)
                  _MonthGrid(
                    month: _month,
                    selected: _selected,
                    markers: markers,
                    onDay: _selectDay,
                  ),
                if (_mode == _CalendarMode.week)
                  Row(
                    children: [
                      for (var index = 0; index < 7; index++)
                        Expanded(
                          child: _Day(
                            day: weekStart.add(Duration(days: index)),
                            selected: _selected,
                            markers: markers,
                            onDay: _selectDay,
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 16),
                if (agendaDays.isEmpty)
                  const CopyText('No hay citas para este periodo.'),
                for (final day in agendaDays) ...[
                  if (_mode != _CalendarMode.day)
                    Text(
                      _dateLabel(context, day),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  if (!eventsByDay.containsKey(day))
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: CopyText('No hay citas para este día.'),
                    ),
                  for (final event
                      in eventsByDay[day] ?? const <SharedCalendarEvent>[])
                    _eventTile(context, event),
                ],
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _edit(),
                  icon: const Icon(Icons.add),
                  label: const CopyText('Añadir cita'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _anniversary(anniversary),
                  icon: const Icon(Icons.favorite_border),
                  label: Text(
                    tr(
                      context,
                      anniversary == null
                          ? 'Fijar aniversario'
                          : 'Editar aniversario',
                    ),
                  ),
                ),
                if (calendar.pending > 0) ...[
                  const SizedBox(height: 16),
                  Text(
                    tr(
                      context,
                      calendar.pending == 1
                          ? '1 cambio pendiente de sincronizar'
                          : '{n} cambios pendientes de sincronizar',
                      {'n': calendar.pending},
                    ),
                  ),
                  if (!widget.automaticSync)
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const CopyText('Ir al chat'),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.markers,
    required this.onDay,
  });

  final DateTime month;
  final DateTime selected;
  final Map<DateTime, Set<bool>> markers;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final locale = MaterialLocalizations.of(context);
    final firstDay = locale.firstDayOfWeekIndex;
    final weekdays = List.generate(
      7,
      (index) => locale.narrowWeekdays[(firstDay + index) % 7],
    );
    final offset = (month.weekday % 7 - firstDay + 7) % 7;
    final days = DateTime.utc(month.year, month.month + 1, 0).day;
    return Column(
      children: [
        Table(
          children: [
            TableRow(
              children: [
                for (final label in weekdays)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(label, textAlign: TextAlign.center),
                  ),
              ],
            ),
            for (var row = 0; row < (days + offset + 6) ~/ 7; row++)
              TableRow(
                children: [
                  for (var column = 0; column < 7; column++)
                    if (row * 7 + column - offset + 1 case final number
                        when number >= 1 && number <= days)
                      _Day(
                        day: DateTime.utc(month.year, month.month, number),
                        selected: selected,
                        markers: markers,
                        onDay: onDay,
                      )
                    else
                      const SizedBox(height: 44),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.selected,
    required this.markers,
    required this.onDay,
  });

  final DateTime day;
  final DateTime selected;
  final Map<DateTime, Set<bool>> markers;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final active = selected == day;
    if (day.year < 1 || day.year > 9999) return const SizedBox(height: 44);
    final color = Theme.of(context).colorScheme;
    final kinds = markers[day] ?? const <bool>{};
    final hasEvents = kinds.isNotEmpty;
    return Semantics(
      label: hasEvents
          ? tr(context, '{fecha}, con citas', {
              'fecha': _dateLabel(context, day),
            })
          : _dateLabel(context, day),
      button: true,
      selected: active,
      excludeSemantics: true,
      onTap: () => onDay(day),
      child: Material(
        color: active ? color.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => onDay(day),
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('${day.day}'),
                const SizedBox(height: 3),
                SizedBox(
                  height: 4,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final anniversary in kinds)
                        Container(
                          width: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: anniversary ? color.tertiary : color.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EventDialog extends StatefulWidget {
  const _EventDialog({required this.day, this.title});

  final DateTime day;
  final String? title;

  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  late DateTime _day = widget.day;
  late final _title = TextEditingController(text: widget.title);
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(_day.year, _day.month, _day.day),
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: 'Elegir fecha',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (date != null && mounted) {
      setState(() {
        _day = CalendarDetails.civilDay(date);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title == null ? 'Nueva cita' : 'Editar cita'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(_dateLabel(context, _day)),
          ),
          TextFormField(
            controller: _title,
            autofocus: true,
            decoration: InputDecoration(
              labelText: tr(context, 'Título de la cita'),
              helperText: 'Hasta 26 bytes UTF-8',
            ),
            validator: (value) {
              final title = value?.trim() ?? '';
              if (title.isEmpty ||
                  utf8.encode(title).length > maxCalendarTitleBytes) {
                return 'Escribe entre 1 y 26 bytes.';
              }
              return null;
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const CopyText('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(
              context,
              CalendarDetails(day: _day, title: _title.text.trim()),
            );
          }
        },
        child: const CopyText('Guardar'),
      ),
    ],
  );
}
