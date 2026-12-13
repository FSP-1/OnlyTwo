import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'relationship_milestone.dart';

typedef _Timeline = ({bool active, List<RelationshipMilestone> milestones});

class RelationshipTimelineScreen extends StatefulWidget {
  const RelationshipTimelineScreen({
    super.key,
    required PairingRepository this.repository,
  }) : archivedMilestones = const [];

  const RelationshipTimelineScreen.archived({
    super.key,
    required List<RelationshipMilestone> milestones,
  }) : repository = null,
       archivedMilestones = milestones;

  final PairingRepository? repository;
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
        ? _MilestoneList(milestones: widget.archivedMilestones)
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
                child: _MilestoneList(milestones: view.milestones),
              );
            },
          ),
  );
}

class _MilestoneList extends StatefulWidget {
  const _MilestoneList({required this.milestones});
  final List<RelationshipMilestone> milestones;

  @override
  State<_MilestoneList> createState() => _MilestoneListState();
}

class _MilestoneListState extends State<_MilestoneList> {
  MilestoneKind? _category;
  bool _horizontal = false;
  final _horizontalScroll = ScrollController();

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.milestones
        .where((milestone) => _category == null || milestone.kind == _category)
        .toList();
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
                onPressed: () => setState(() => _horizontal = !_horizontal),
              ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(child: Text(tr(context, 'Todavía no hay hitos.')))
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
                  itemBuilder: (_, index) => _MilestoneCard(
                    milestone: visible[index],
                    dateHeader:
                        index == 0 ||
                        visible[index - 1].day != visible[index].day,
                  ),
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
};

class _MilestoneCard extends StatelessWidget {
  const _MilestoneCard({required this.milestone, required this.dateHeader});
  final RelationshipMilestone milestone;
  final bool dateHeader;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = _milestoneStyle(milestone.kind);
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
            title: Text(milestone.title ?? tr(context, label)),
            subtitle: milestone.title == null ? null : Text(tr(context, label)),
          ),
        ),
      ],
    );
  }
}
