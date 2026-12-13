import 'package:material_ui/material_ui.dart';

import '../appearance/appearance_settings.dart';
import '../appearance/onlytwo_theme.dart';
import '../appearance/retro_icon.dart';
import '../couple/couple_activity.dart';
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
    this.onTimeline,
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
  final VoidCallback? onTimeline;
  final DateTime Function() clock;

  @override
  State<CoupleHomeScreen> createState() => _CoupleHomeScreenState();
}

class _CoupleHomeScreenState extends State<CoupleHomeScreen>
    with WidgetsBindingObserver, RelationshipUpdates<CoupleHomeScreen> {
  late Future<CoupleSummary> _summary = _load();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    watchRelationship(widget.repository, _refresh);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<CoupleSummary> _load() async {
    await widget.identity.load();
    return widget.repository.loadCoupleSummary();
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

  Future<void> _chooseMood(CoupleMood current) async {
    final choice = await showModalBottomSheet<CoupleMood>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final mood in CoupleMood.values)
              ListTile(
                leading: Icon(_moodIcon(mood)),
                title: Text(mood.label),
                selected: mood == current,
                onTap: () => Navigator.pop(context, mood),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null || choice == current) return;
    try {
      await widget.repository.setMood(choice);
      if (mounted) await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar el estado.')),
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
          const Text('No se pudo cargar el inicio de pareja.'),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _refresh, child: const Text('Reintentar')),
        ],
      );
    }
    final active = summary.stage == PairingStage.active;
    final pairing = summary.stage != PairingStage.idle && !active;
    final linkedAt = summary.linkedAt;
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
              const _CoupleEmblem(),
              const SizedBox(height: 16),
              Text(
                'Nuestro espacio',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                  letterSpacing: -.8,
                ),
              ),
              const SizedBox(height: 8),
              if (active && linkedAt != null && days != null) ...[
                Text(
                  days == 1 ? '1 día de vínculo' : '$days días de vínculo',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Desde el ${_spanishDate(linkedAt)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ] else ...[
                Text(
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
                  Text(
                    'Fecha de vinculación no disponible.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ] else ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: widget.onCouple,
                    child: Text(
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
        if (active) ...[
          const SizedBox(height: 16),
          _MoodCard(
            activity: summary.activity,
            onEdit: () => _chooseMood(summary.activity.ownMood),
          ),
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

IconData _moodIcon(CoupleMood mood) => switch (mood) {
  CoupleMood.none => Icons.do_not_disturb_on_outlined,
  CoupleMood.happy => Icons.sentiment_satisfied_alt_outlined,
  CoupleMood.calm => Icons.spa_outlined,
  CoupleMood.talk => Icons.chat_bubble_outline,
  CoupleMood.hardDay => Icons.favorite_border,
  CoupleMood.space => Icons.dark_mode_outlined,
};

class _MoodCard extends StatelessWidget {
  const _MoodCard({required this.activity, required this.onEdit});

  final CoupleActivity activity;
  final VoidCallback onEdit;

  Widget _status(String person, CoupleMood mood) => Row(
    children: [
      Icon(_moodIcon(mood), size: 18),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          '$person · ${mood == CoupleMood.none ? 'Sin compartir' : mood.label}',
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cómo estamos', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          _status('Mi estado', activity.ownMood),
          const SizedBox(height: 4),
          _status('Mi pareja', activity.peerMood),
          if (activity.ownMoodPending) ...[
            const SizedBox(height: 8),
            const Text('Pendiente de sincronizar desde el chat.'),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: onEdit,
              child: const Text('Editar mi estado'),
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
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontFamily: retro ? pixelFont : null,
                fontSize: retro ? 10 : null,
                height: retro ? 1.65 : null,
                fontWeight: retro ? FontWeight.normal : FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              detail,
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
  const _CoupleEmblem();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 118,
      height: 72,
      child: Stack(
        children: const [
          Positioned(
            left: 7,
            child: CircleAvatar(
              radius: 29,
              backgroundColor: Color(0xFFDEA4B9),
              child: Icon(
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
              backgroundColor: Color(0xFFC9B0CB),
              child: Icon(
                Icons.person_rounded,
                color: Color(0xFFFFF7F9),
                size: 35,
              ),
            ),
          ),
          Positioned(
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

String _spanishDate(DateTime date) {
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  final local = date.toLocal();
  return '${local.day} de ${months[local.month - 1]} de ${local.year}';
}
