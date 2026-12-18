import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../help/app_help.dart';
import '../integration/item_links_button.dart';
import '../integration/shared_item_navigation.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'relationship_milestone.dart';

typedef _Timeline = ({bool active, List<RelationshipMilestone> milestones});

class RelationshipTimelineScreen extends StatefulWidget {
  const RelationshipTimelineScreen({
    super.key,
    required PairingRepository this.repository,
    this.clock = DateTime.now,
  }) : archivedMilestones = const [];

  const RelationshipTimelineScreen.archived({
    super.key,
    required List<RelationshipMilestone> milestones,
    this.clock = DateTime.now,
  }) : repository = null,
       archivedMilestones = milestones;

  final PairingRepository? repository;
  final DateTime Function() clock;
  final List<RelationshipMilestone> archivedMilestones;

  @override
  State<RelationshipTimelineScreen> createState() =>
      _RelationshipTimelineScreenState();
}

class _RelationshipTimelineScreenState extends State<RelationshipTimelineScreen>
    with RelationshipUpdates<RelationshipTimelineScreen> {
  late Future<_Timeline>? _timeline = widget.repository?.loadTimeline();

  @override
  void initState() {
    super.initState();
    watchRelationship(widget.repository, _refresh);
  }

  Future<void> _refresh() async {
    final future = widget.repository!.loadTimeline();
    setState(() {
      _timeline = future;
    });
    try {
      await future;
    } catch (_) {
      // The FutureBuilder displays the error and allows a retry.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        HelpButton(HelpTopic.timeline, readOnly: widget.repository == null),
      ],
      title: Text(
        tr(
          context,
          widget.repository == null
              ? 'Línea del tiempo archivada'
              : 'Línea del tiempo',
        ),
      ),
    ),
    body: widget.repository == null
        ? _MilestoneList(
            milestones: widget.archivedMilestones,
            today: widget.clock(),
          )
        : FutureBuilder<_Timeline>(
            future: _timeline,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: _refresh,
                    child: const CopyText(
                      'Volver a cargar la línea del tiempo',
                    ),
                  ),
                );
              }
              final view = snapshot.data;
              if (view == null) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!view.active) {
                return const Center(
                  child: CopyText(
                    'Vincula los móviles para ver vuestra historia.',
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: _refresh,
                child: _MilestoneList(
                  milestones: view.milestones,
                  today: widget.clock(),
                  repository: widget.repository,
                ),
              );
            },
          ),
  );
}

class _MilestoneList extends StatefulWidget {
  const _MilestoneList({
    required this.milestones,
    required this.today,
    this.repository,
  });
  final DateTime today;
  final PairingRepository? repository;
  final List<RelationshipMilestone> milestones;

  @override
  State<_MilestoneList> createState() => _MilestoneListState();
}

class _MilestoneListState extends State<_MilestoneList> {
  MilestoneKind? _category;
  bool _horizontal = false;
  bool _cards = false;
  bool _reverse = false;
  bool _pastDates = false;
  bool _linkedOnly = false;
  final _horizontalScroll = ScrollController();

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.today;
    final today = DateTime.utc(now.year, now.month, now.day);
    final visible = widget.milestones.where((milestone) {
      final day = milestone.day;
      return (_category == null || milestone.kind == _category) &&
          (!_linkedOnly || milestone.relatedCount > 0) &&
          (!_pastDates ||
              (day.year < today.year &&
                  day.month == today.month &&
                  day.day == today.day));
    }).toList()..sort(RelationshipMilestone.newestFirst);
    if (_reverse) {
      visible.sort((a, b) => RelationshipMilestone.newestFirst(b, a));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<MilestoneKind>(
                value: _category,
                hint: Text(tr(context, 'Todos los hitos')),
                items: [
                  DropdownMenuItem<MilestoneKind>(
                    child: Text(tr(context, 'Todos los hitos')),
                  ),
                  for (final kind in MilestoneKind.values)
                    DropdownMenuItem(
                      value: kind,
                      child: Text(tr(context, _milestoneStyle(kind).$1)),
                    ),
                ],
                onChanged: (value) => setState(() => _category = value),
              ),
              IconButton(
                tooltip: tr(
                  context,
                  _horizontal ? 'Vista vertical' : 'Vista horizontal',
                ),
                icon: Icon(
                  _horizontal
                      ? Icons.view_agenda_outlined
                      : Icons.view_carousel_outlined,
                ),
                onPressed: () => setState(() {
                  _horizontal = !_horizontal;
                  _cards = false;
                }),
              ),
              IconButton(
                tooltip: tr(context, 'Vista de tarjetas'),
                isSelected: _cards,
                icon: const Icon(Icons.grid_view),
                onPressed: () => setState(() {
                  _cards = !_cards;
                  _horizontal = false;
                }),
              ),
              IconButton(
                tooltip: tr(
                  context,
                  _reverse ? 'Más recientes primero' : 'Más antiguos primero',
                ),
                icon: const Icon(Icons.swap_vert),
                onPressed: () => setState(() => _reverse = !_reverse),
              ),
              FilterChip(
                label: const CopyText('Un día como hoy'),
                selected: _pastDates,
                onSelected: (value) => setState(() => _pastDates = value),
              ),
              if (widget.repository != null)
                FilterChip(
                  label: const CopyText('Con vínculos'),
                  selected: _linkedOnly,
                  onSelected: (value) => setState(() => _linkedOnly = value),
                ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(child: Text(tr(context, 'Todavía no hay hitos.')))
              : _cards
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = (constraints.maxWidth / 280).floor().clamp(
                      1,
                      3,
                    );
                    return ListView.builder(
                      key: const ValueKey('timeline-cards'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      itemCount: (visible.length + columns - 1) ~/ columns,
                      itemBuilder: (_, row) => Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (
                            var index = row * columns;
                            index < (row + 1) * columns;
                            index++
                          )
                            Expanded(
                              child: index >= visible.length
                                  ? const SizedBox.shrink()
                                  : Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: _MilestoneCard(
                                        milestone: visible[index],
                                        dateHeader: true,
                                        today: today,
                                        repository: widget.repository,
                                      ),
                                    ),
                            ),
                        ],
                      ),
                    );
                  },
                )
              : _horizontal
              ? Scrollbar(
                  controller: _horizontalScroll,
                  thumbVisibility: true,
                  child: ListView.separated(
                    key: const ValueKey('timeline-horizontal'),
                    controller: _horizontalScroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, index) => SizedBox(
                      width: 245,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: _MilestoneCard(
                          milestone: visible[index],
                          dateHeader: true,
                          today: today,
                          repository: widget.repository,
                        ),
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  key: const ValueKey('timeline-vertical'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final item = visible[index];
                    final prior = index == 0 ? null : visible[index - 1].day;
                    final newMonth =
                        prior?.year != item.day.year ||
                        prior?.month != item.day.month;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (newMonth)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                            child: Text(
                              MaterialLocalizations.of(context)
                                  .formatMonthYear(item.day),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        _MilestoneCard(
                          milestone: item,
                          dateHeader: prior != item.day,
                          today: today,
                          repository: widget.repository,
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

(String, IconData) _milestoneStyle(MilestoneKind kind) => switch (kind) {
  MilestoneKind.linked => ('Inicio del vínculo', Icons.favorite_border),
  MilestoneKind.calendar => (
    'Cita del calendario',
    Icons.calendar_today_outlined,
  ),
  MilestoneKind.photo => ('Recuerdo del álbum', Icons.photo_outlined),
  MilestoneKind.journal => ('Entrada del diario', Icons.menu_book_outlined),
  MilestoneKind.unlinked => ('Cierre del vínculo', Icons.link_off),
  MilestoneKind.anniversary => ('Aniversario', Icons.favorite),
  MilestoneKind.goal => ('Meta con fecha límite', Icons.flag_outlined),
};

class _MilestoneCard extends StatelessWidget {
  const _MilestoneCard({
    required this.milestone,
    required this.dateHeader,
    required this.today,
    this.repository,
  });
  final DateTime today;
  final PairingRepository? repository;
  final RelationshipMilestone milestone;
  final bool dateHeader;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = _milestoneStyle(milestone.kind);
    final title = milestone.title ?? tr(context, label);
    final source = milestone.source;
    final repo = repository;
    final upcoming = milestone.day.isAfter(today);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dateHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
            child: Semantics(
              header: true,
              child: Text(
                MaterialLocalizations.of(context).formatFullDate(milestone.day),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ),
        Card(
          child: ListTile(
            leading: Icon(icon),
            title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              [
                if (milestone.title != null) tr(context, label),
                if (upcoming) tr(context, 'Próximamente'),
                if (milestone.relatedCount > 0)
                  tr(
                    context,
                    milestone.relatedCount == 1 ? '1 vínculo' : '{n} vínculos',
                    {'n': milestone.relatedCount},
                  ),
              ].join(' · '),
            ),
            onTap: source == null || repo == null
                ? null
                : () => openSharedItem(context, repo, source),
            trailing:
                source == null || repo == null || milestone.relatedCount == 0
                ? null
                : ItemLinksButton(
                    repository: repo,
                    item: (ref: source, title: title),
                  ),
          ),
        ),
      ],
    );
  }
}
