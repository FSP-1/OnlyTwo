import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'shared_calendar_event.dart';

String _dateLabel(BuildContext context, DateTime day) =>
    MaterialLocalizations.of(context).formatFullDate(day);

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
  });

  final PairingRepository repository;
  final bool automaticSync;
  final DateTime Function() clock;

  @override
  State<SharedCalendarScreen> createState() => _SharedCalendarScreenState();
}

class _SharedCalendarScreenState extends State<SharedCalendarScreen>
    with RelationshipUpdates<SharedCalendarScreen> {
  late DateTime _selected = CalendarDetails.civilDay(widget.clock().toLocal());
  late DateTime _month = DateTime.utc(_selected.year, _selected.month);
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
          _month = DateTime.utc(result.day.year, result.day.month);
        });
      }
    });
  }

  Future<void> _anniversary(SharedCalendarEvent? event) async {
    final day = event?.details.day ?? _selected;
    final picked = await showDatePicker(
      context: context,
      initialDate: day.year < 1900
          ? DateTime(1900)
          : DateTime(day.year, day.month, day.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(9999, 12, 31),
      helpText: tr(context, 'Fecha de aniversario'),
    );
    if (picked == null || !mounted) return;
    await _change(() async {
      await widget.repository.saveAnniversary(picked);
      if (mounted) {
        setState(() {
          _selected = CalendarDetails.civilDay(picked);
          _month = DateTime.utc(picked.year, picked.month);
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
          .showSnackBar(SnackBar(content: Text(message)));

  void _moveMonth(int offset) {
    final next = DateTime.utc(_month.year, _month.month + offset);
    if (next.year < 1 || next.year > 9999) return;
    setState(() {
      _month = next;
      _selected = next;
    });
  }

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
          final agenda = calendar.events.where(
            (event) => event.dayIn(_selected.year) == _selected,
          );
          final dates = calendar.events
              .map((event) => event.dayIn(_month.year))
              .nonNulls
              .toSet();
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                _MonthGrid(
                  month: _month,
                  selected: _selected,
                  dates: dates,
                  onMonth: _moveMonth,
                  onDay: (day) => setState(() {
                    _selected = day;
                  }),
                ),
                const SizedBox(height: 16),
                Text(
                  _dateLabel(context, _selected),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (agenda.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: CopyText('No hay citas para este día.'),
                  ),
                for (final event in agenda)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(
                      event.isAnniversary
                          ? tr(context, 'Aniversario')
                          : event.details.title,
                    ),
                    trailing: event.isAnniversary
                        ? IconButton(
                            onPressed: _busy ? null : () => _anniversary(event),
                            icon: const Icon(Icons.edit_outlined),
                            tooltip: tr(context, 'Editar aniversario'),
                          )
                        : PopupMenuButton<bool>(
                            tooltip: tr(context, 'Opciones de {titulo}', {
                              'titulo': event.details.title,
                            }),
                            enabled: !_busy,
                            onSelected: (edit) =>
                                edit ? _edit(event) : _delete(event),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: true,
                                child: CopyText('Editar'),
                              ),
                              PopupMenuItem(
                                value: false,
                                child: CopyText('Eliminar'),
                              ),
                            ],
                          ),
                  ),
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
    required this.dates,
    required this.onMonth,
    required this.onDay,
  });

  final DateTime month;
  final DateTime selected;
  final Set<DateTime> dates;
  final ValueChanged<int> onMonth;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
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
        Row(
          children: [
            IconButton(
              tooltip: tr(context, 'Mes anterior'),
              onPressed: () => onMonth(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                locale.formatMonthYear(month),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: tr(context, 'Mes siguiente'),
              onPressed: () => onMonth(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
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
                        dates: dates,
                        onDay: onDay,
                        color: color,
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
    required this.dates,
    required this.onDay,
    required this.color,
  });

  final DateTime day;
  final DateTime selected;
  final Set<DateTime> dates;
  final ValueChanged<DateTime> onDay;
  final ColorScheme color;

  @override
  Widget build(BuildContext context) {
    final active = selected == day;
    final hasEvents = dates.contains(day);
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
                  width: 4,
                  child: hasEvents
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            color: color.primary,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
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
