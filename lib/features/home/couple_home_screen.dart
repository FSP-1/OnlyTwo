import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../appearance/appearance_settings.dart';
import '../appearance/onlytwo_theme.dart';
import '../appearance/retro_icon.dart';
import '../calendar/shared_calendar_event.dart';
import '../couple/couple_activity.dart';
import 'couple_dashboard_data.dart';
import 'dashboard_layout.dart';
import 'dashboard_panels.dart';
import '../couple/emotional_connection_sheet.dart';
import '../identity/local_identity_repository.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';

class CoupleHomeScreen extends StatefulWidget {
  const CoupleHomeScreen({
    super.key,
    required this.identity,
    required this.repository,
    required this.onChat,
    required this.onCouple,
    this.onCalendar,
    this.onAlbum,
    this.onJournal,
    this.onGoals,
    this.onActivities,
    this.onTimeline,
    this.onStatistics,
    this.clock = DateTime.now,
  });

  final LocalIdentityRepository identity;
  final PairingRepository repository;
  final VoidCallback onChat;
  final VoidCallback onCouple;
  final VoidCallback? onCalendar;
  final VoidCallback? onAlbum;
  final VoidCallback? onJournal;
  final VoidCallback? onGoals;
  final VoidCallback? onActivities;
  final VoidCallback? onTimeline;
  final VoidCallback? onStatistics;
  final DateTime Function() clock;

  @override
  State<CoupleHomeScreen> createState() => _CoupleHomeScreenState();
}

class _CoupleHomeScreenState extends State<CoupleHomeScreen>
    with WidgetsBindingObserver, RelationshipUpdates<CoupleHomeScreen> {
  late Future<CoupleSummary> _summary = _load();
  DashboardLayout _dashboardLayout = const DashboardLayout();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    watchRelationship(widget.repository, _refresh);
    _loadLayout();
  }

  Future<void> _loadLayout() async {
    final layout = await DashboardLayout.load();
    if (mounted) setState(() => _dashboardLayout = layout);
  }

  Future<void> _editLayout() async {
    final layout = await editDashboardLayout(context, _dashboardLayout);
    if (!mounted || layout == null) return;
    try {
      await layout.save();
      if (mounted) setState(() => _dashboardLayout = layout);
    } catch (_) {
      if (mounted) _showFeedback('No se pudo guardar el cambio.');
    }
  }

  void _showFeedback(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: CopyText(message)));

  Future<void> _sendHug() async {
    try {
      await _sendGesture(CoupleGesture.hug);
    } catch (_) {
      if (mounted) _showFeedback('No se pudo guardar el cambio.');
    }
  }

  Future<void> _sendGesture(CoupleGesture gesture) async {
    await widget.repository.sendGesture(gesture);
    if (mounted) _showFeedback('Gesto pendiente de compartir.');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<CoupleSummary> _load() async {
    await widget.identity.load();
    return widget.repository.loadCoupleSummary(includeDashboard: true);
  }

  Future<void> _refresh() async {
    final load = _load();
    setState(() {
      _summary = load;
    });
    try {
      await load;
    } catch (_) {
      // The FutureBuilder presents the error and recovery action.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _refresh();
  }

  Future<void> _chooseMood(CoupleActivity activity) async {
    final choice = await showModalBottomSheet<EmotionalChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => EmotionalConnectionSheet(
        mood: activity.ownMood,
        note: activity.ownMoodNote,
      ),
    );
    if (!mounted || choice == null) return;
    try {
      final gesture = choice.gesture;
      if (gesture == null) {
        await widget.repository.setMood(choice.mood, note: choice.note);
      } else {
        await _sendGesture(gesture);
      }
      if (mounted) await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: CopyText('No se pudo guardar el cambio.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: const [HelpButton(HelpTopic.home)],
      title: Text(
        'OnlyTwo',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w800,
          letterSpacing: -.6,
        ),
      ),
    ),
    body: SafeArea(
      child: FutureBuilder<CoupleSummary>(
        future: _summary,
        builder: (context, snapshot) => RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: _content(context, snapshot),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context, AsyncSnapshot<CoupleSummary> snapshot) {
    final summary = snapshot.data;
    if (snapshot.connectionState == ConnectionState.waiting &&
        summary == null) {
      return const LinearProgressIndicator();
    }
    if (snapshot.hasError || summary == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CopyText('No se pudo cargar el inicio de pareja.'),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _refresh,
            child: const CopyText('Reintentar'),
          ),
        ],
      );
    }
    final active = summary.stage == PairingStage.active;
    final pairing = summary.stage != PairingStage.idle && !active;
    final linkedAt = summary.linkedAt;
    final dashboard = summary.dashboard;
    final today = CalendarDetails.civilDay(widget.clock().toLocal());
    final start = dashboard?.anniversary?.details.day;
    final localName = summary.localProfile.displayName;
    final peerName = summary.activity
        .sharedProfile(incoming: true)
        ?.profile
        .name;
    final togetherDays = start == null ? null : today.difference(start).inDays;
    final months = start == null
        ? 0
        : completedRelationshipMonths(start, today);
    final years = months ~/ 12;
    final remainder = months % 12;

    final days = linkedAt == null ? null : _daysSince(linkedAt, widget.clock());
    final theme = Theme.of(context);
    final classic =
        VisualStyle.of(context) == AppearanceStyle.standard &&
        theme.brightness == Brightness.light &&
        theme.colorScheme.primary == _classicPrimary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppearancePanel(
          featured: true,
          featuredGradient: classic ? _classicCoupleGradient : null,
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          child: Column(
            children: [
              _CoupleEmblem(
                local: summary.localProfile.photo,
                peer: summary.activity
                    .sharedProfile(incoming: true)
                    ?.profile
                    .photo,
              ),
              const SizedBox(height: 16),
              CopyText(
                'Nuestro espacio',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                  letterSpacing: -.8,
                ),
              ),
              const SizedBox(height: 8),
              if (active &&
                  localName.isNotEmpty &&
                  peerName != null &&
                  peerName.isNotEmpty)
                Text(
                  tr(context, '{local} y {pareja}', {
                    'local': localName,
                    'pareja': peerName,
                  }),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              if (active && start != null && togetherDays != null) ...[
                Text(
                  tr(
                    context,
                    togetherDays == 1 ? '1 día juntos' : '{n} días juntos',
                    {
                      'n': MaterialLocalizations.of(context)
                          .formatDecimal(togetherDays < 0 ? 0 : togetherDays),
                    },
                  ),
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                if (months > 0)
                  Text(
                    [
                      if (years > 0)
                        tr(context, years == 1 ? '1 año' : '{n} años', {
                          'n': years,
                        }),
                      if (remainder > 0)
                        tr(context, remainder == 1 ? '1 mes' : '{n} meses', {
                          'n': remainder,
                        }),
                    ].join(' · '),
                    textAlign: TextAlign.center,
                  ),
                Text(
                  tr(context, 'Desde el {fecha}', {
                    'fecha': MaterialLocalizations.of(context)
                        .formatFullDate(start),
                  }),
                  textAlign: TextAlign.center,
                ),
              ] else if (active && linkedAt != null && days != null) ...[
                Text(
                  tr(
                    context,
                    days == 1 ? '1 día de vínculo' : '{n} días de vínculo',
                    {'n': days},
                  ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(context, 'Desde el {fecha}', {
                    'fecha': MaterialLocalizations.of(context)
                        .formatFullDate(linkedAt.toLocal()),
                  }),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ] else ...[
                CopyText(
                  active
                      ? 'Vínculo activo'
                      : pairing
                      ? 'Vinculación en curso'
                      : 'Preparad vuestro espacio',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (active) ...[
                  const SizedBox(height: 4),
                  CopyText(
                    'Fecha de vinculación no disponible.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ] else ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: widget.onCouple,
                    child: CopyText(
                      pairing
                          ? 'Continuar vinculación'
                          : 'Vincular dispositivos',
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        if (active && dashboard != null) ...[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: _editLayout,
              icon: const Icon(Icons.tune),
              label: const CopyText('Personalizar Inicio'),
            ),
          ),
          for (final block in _dashboardLayout.order)
            if (!_dashboardLayout.hidden.contains(block)) ...[
              const SizedBox(height: 12),
              switch (block) {
                DashboardBlock.mood => _MoodCard(
                  activity: summary.activity,
                  onEdit: () => _chooseMood(summary.activity),
                  onHug: _sendHug,
                ),
                DashboardBlock.calendar => DashboardDates(
                  data: dashboard,
                  today: today,
                  onCalendar: widget.onCalendar,
                ),
                DashboardBlock.statistics => DashboardCounts(
                  data: dashboard,
                  onStatistics: widget.onStatistics,
                ),
                DashboardBlock.memories => DashboardMemories(
                  data: dashboard,
                  onAlbum: widget.onAlbum,
                ),
              },
            ],
        ],
        if (active || summary.archivedRelationships > 0) ...[
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = active && constraints.maxWidth >= 320
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  if (active)
                    SizedBox(
                      width: width,
                      child: _Shortcut(
                        icon: Icons.chat_bubble_outline_rounded,
                        retroGlyph: RetroGlyph.chat,
                        title: 'Chat privado',
                        detail: switch (summary.pendingMessages) {
                          0 => 'Vuestra conversación',
                          1 => '1 mensaje pendiente',
                          final count => '$count mensajes pendientes',
                        },
                        onTap: widget.onChat,
                      ),
                    ),
                  if (active && widget.onCalendar != null)
                    SizedBox(
                      width: width,
                      child: _Shortcut(
                        icon: Icons.calendar_month_outlined,
                        retroGlyph: RetroGlyph.calendar,
                        title: 'Calendario',
                        detail: 'Vuestras citas',
                        onTap: widget.onCalendar!,
                      ),
                    ),
                  if (active && widget.onJournal != null)
                    SizedBox(
                      width: width,
                      child: _Shortcut(
                        icon: Icons.menu_book_outlined,
                        retroGlyph: RetroGlyph.journal,
                        title: 'Diario',
                        detail: 'Vuestras entradas',
                        onTap: widget.onJournal!,
                      ),
                    ),
                  if (active && widget.onGoals != null)
                    SizedBox(
                      width: width,
                      child: _Shortcut(
                        icon: Icons.flag_outlined,
                        retroGlyph: RetroGlyph.flag,
                        title: 'Metas',
                        detail: 'Vuestra lista de deseos',
                        onTap: widget.onGoals!,
                      ),
                    ),
                  if (active && widget.onActivities != null)
                    SizedBox(
                      width: width,
                      child: _Shortcut(
                        icon: Icons.forum_outlined,
                        retroGlyph: RetroGlyph.chat,
                        title: 'Preguntas y actividades',
                        detail: 'Ideas para hacer juntos',
                        onTap: widget.onActivities!,
                      ),
                    ),
                  if (active && widget.onTimeline != null)
                    SizedBox(
                      width: width,
                      child: _Shortcut(
                        icon: Icons.timeline,
                        retroGlyph: RetroGlyph.timeline,
                        title: 'Línea del tiempo',
                        detail: 'Vuestra historia',
                        onTap: widget.onTimeline!,
                      ),
                    ),
                  if (active && widget.onStatistics != null)
                    SizedBox(
                      width: width,
                      child: _Shortcut(
                        icon: Icons.insights_outlined,
                        retroGlyph: RetroGlyph.timeline,
                        title: 'Estadísticas de pareja',
                        detail: 'Resumen por año',
                        onTap: widget.onStatistics!,
                      ),
                    ),
                  if (active && widget.onAlbum != null)
                    SizedBox(
                      width: width,
                      child: _Shortcut(
                        icon: Icons.photo_library_outlined,
                        retroGlyph: RetroGlyph.photo,
                        title: 'Recuerdos',
                        detail: 'Vuestro álbum de fotos',
                        onTap: widget.onAlbum!,
                      ),
                    ),
                  SizedBox(
                    width:
                        active &&
                            (widget.onAlbum != null ||
                                widget.onCalendar == null)
                        ? width
                        : constraints.maxWidth,
                    child: _Shortcut(
                      icon: Icons.favorite_border_rounded,
                      retroGlyph: RetroGlyph.heart,
                      title: active
                          ? 'Nuestro vínculo'
                          : 'Relaciones archivadas',
                      detail: active
                          ? 'Vinculación e historial'
                          : 'Consultar historial',
                      onTap: widget.onCouple,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _MoodCard extends StatelessWidget {
  const _MoodCard({
    required this.activity,
    required this.onEdit,
    required this.onHug,
  });

  final CoupleActivity activity;
  final VoidCallback onEdit;
  final VoidCallback onHug;

  Widget _status(
    BuildContext context,
    String person,
    CoupleMood mood,
    String note,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(moodIcon(mood), size: 18),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$person · ${tr(context, mood == CoupleMood.none ? 'Sin compartir' : mood.label)}',
            ),
            if (note.isNotEmpty) Text(note),
          ],
        ),
      ),
    ],
  );

  String _partnerName(BuildContext context) {
    final name = activity.sharedProfile(incoming: true)?.profile.name;
    return name == null || name.isEmpty ? tr(context, 'Mi pareja') : name;
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CopyText(
            'Cómo estamos',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _status(
            context,
            tr(context, 'Mi estado'),
            activity.ownMood,
            activity.ownMoodNote,
          ),
          const SizedBox(height: 4),
          _status(
            context,
            _partnerName(context),
            activity.peerMood,
            activity.peerMoodNote,
          ),
          if (activity.latestPeerGesture case final gesture?) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(gestureIcon(gesture), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(context, 'Gesto de {pareja}: {gesto}', {
                      'pareja': _partnerName(context),
                      'gesto': tr(context, gesture.label),
                    }),
                  ),
                ),
              ],
            ),
          ],
          if (activity.ownMoodPending || activity.ownGesturePending) ...[
            const SizedBox(height: 8),
            const CopyText('Pendiente de sincronizar desde el chat.'),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: onEdit,
                  child: const CopyText('Editar mi estado'),
                ),
                FilledButton.icon(
                  onPressed: onHug,
                  icon: Icon(gestureIcon(CoupleGesture.hug)),
                  label: const CopyText('Enviar un abrazo'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.retroGlyph,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final RetroGlyph retroGlyph;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final retro = VisualStyle.of(context) == AppearanceStyle.retro;
    return AppearancePanel(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(retro ? 0 : 12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: retro
                    ? RetroIcon(retroGlyph, color: colors.onPrimaryContainer)
                    : Icon(icon, size: 20, color: colors.onPrimaryContainer),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(context, title),
              style: theme.textTheme.titleSmall?.copyWith(
                fontFamily: retro ? pixelFont : null,
                fontSize: retro ? 10 : null,
                height: retro ? 1.65 : null,
                fontWeight: retro ? FontWeight.normal : FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              tr(context, detail),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final _classicPrimary = ColorScheme.fromSeed(
  seedColor: AppearanceSettings.defaultSeed,
).primary;
const _classicCoupleGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFBE4EB), Color(0xFFF3EBF6), Color(0xFFFFEFEA)],
);

class _CoupleEmblem extends StatelessWidget {
  const _CoupleEmblem({this.local, this.peer});
  final Uint8List? local;
  final Uint8List? peer;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 118,
      height: 72,
      child: Stack(
        children: [
          Positioned(
            left: 7,
            child: CircleAvatar(
              radius: 29,
              backgroundColor: const Color(0xFFDEA4B9),
              backgroundImage: local == null ? null : MemoryImage(local!),
              child: local != null
                  ? null
                  : const Icon(
                      Icons.person_rounded,
                      color: Color(0xFFFFF7F9),
                      size: 35,
                    ),
            ),
          ),
          Positioned(
            right: 7,
            child: CircleAvatar(
              radius: 29,
              backgroundColor: const Color(0xFFC9B0CB),
              backgroundImage: peer == null ? null : MemoryImage(peer!),
              child: peer != null
                  ? null
                  : const Icon(
                      Icons.person_rounded,
                      color: Color(0xFFFFF7F9),
                      size: 35,
                    ),
            ),
          ),
          const Positioned(
            bottom: 0,
            left: 44,
            child: Icon(
              Icons.favorite_rounded,
              size: 30,
              color: Color(0xFFAC5276),
            ),
          ),
        ],
      ),
    ),
  );
}

int _daysSince(DateTime linkedAt, DateTime now) {
  DateTime day(DateTime value) {
    final local = value.toLocal();
    return DateTime.utc(local.year, local.month, local.day);
  }

  final days = day(now).difference(day(linkedAt)).inDays;
  return days < 0 ? 0 : days;
}
