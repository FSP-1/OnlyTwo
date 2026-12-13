import 'package:material_ui/material_ui.dart';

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
        widget.repository == null
            ? 'Línea del tiempo archivada'
            : 'Línea del tiempo',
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
                    child: const Text('Volver a cargar la línea del tiempo'),
                  ),
                );
              }
              final view = snapshot.data;
              if (view == null) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!view.active) {
                return const Center(
                  child: Text('Vincula los móviles para ver vuestra historia.'),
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

class _MilestoneList extends StatelessWidget {
  const _MilestoneList({required this.milestones});

  final List<RelationshipMilestone> milestones;

  @override
  Widget build(BuildContext context) => ListView.builder(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(16),
    itemCount: milestones.isEmpty ? 1 : milestones.length,
    itemBuilder: (context, index) {
      if (milestones.isEmpty) {
        return const Center(child: Text('Todavía no hay hitos.'));
      }
      final milestone = milestones[index];
      final (label, icon) = switch (milestone.kind) {
        MilestoneKind.linked => ('Inicio del vínculo', Icons.favorite_border),
        MilestoneKind.calendar => (
          'Cita del calendario',
          Icons.calendar_today_outlined,
        ),
        MilestoneKind.photo => ('Recuerdo del álbum', Icons.photo_outlined),
        MilestoneKind.journal => (
          'Entrada del diario',
          Icons.menu_book_outlined,
        ),
        MilestoneKind.unlinked => ('Cierre del vínculo', Icons.link_off),
      };
      final text = milestone.title;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (index == 0 || milestones[index - 1].day != milestone.day)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
              child: Semantics(
                header: true,
                child: Text(
                  MaterialLocalizations.of(context)
                      .formatFullDate(milestone.day),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ),
          Card(
            child: ListTile(
              leading: Icon(icon),
              title: Text(text ?? label),
              subtitle: text == null ? null : Text(label),
            ),
          ),
        ],
      );
    },
  );
}
