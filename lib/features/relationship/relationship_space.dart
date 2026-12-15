import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../calendar/anniversary_picker.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/pairing_screen.dart';
import '../pairing/relationship_updates.dart';

class RelationshipSpace extends StatelessWidget {
  const RelationshipSpace({super.key, required this.repository});

  final PairingRepository repository;

  @override
  Widget build(BuildContext context) => PairingScreen(
    repository: repository,
    title: 'Nosotros',
    activeOverview: _RelationshipOverview(repository: repository),
  );
}

typedef _Overview = ({
  String localName,
  String? partnerName,
  DateTime? anniversary,
  DateTime? linkedAt,
});

class _RelationshipOverview extends StatefulWidget {
  const _RelationshipOverview({required this.repository});

  final PairingRepository repository;

  @override
  State<_RelationshipOverview> createState() => _RelationshipOverviewState();
}

class _RelationshipOverviewState extends State<_RelationshipOverview>
    with RelationshipUpdates<_RelationshipOverview> {
  late Future<_Overview> _overview = _load();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    watchRelationship(widget.repository, _refresh);
  }

  Future<_Overview> _load() async {
    final couple = await widget.repository.loadCoupleSummary();
    final calendar = await widget.repository.loadCalendar();
    return (
      localName: couple.localProfile.displayName,
      partnerName: couple.activity.sharedProfile(incoming: true)?.profile.name,
      anniversary: calendar.events
          .where((event) => event.isAnniversary)
          .firstOrNull
          ?.details
          .day,
      linkedAt: couple.linkedAt,
    );
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _overview = _load());
  }

  Future<void> _edit(DateTime? current) async {
    setState(() => _editing = true);
    try {
      final picked = await pickAnniversaryDate(
        context,
        current ?? DateTime.now(),
        label: 'Fecha de inicio de la relación',
      );
      if (picked != null && mounted) {
        await widget.repository.saveAnniversary(picked);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: CopyText('No se pudo guardar la fecha.')),
        );
      }
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _overview,
    builder: (context, snapshot) {
      final view = snapshot.data;
      if (snapshot.hasError) {
        return OutlinedButton(
          onPressed: _refresh,
          child: const CopyText('Reintentar'),
        );
      }
      if (view == null) return const LinearProgressIndicator();

      final dates = MaterialLocalizations.of(context);
      final local = view.localName;
      final partner = view.partnerName ?? tr(context, 'Mi pareja');
      final anniversary = view.anniversary;
      final linkedAt = view.linkedAt;

      return Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.favorite_outline),
              title: Text(
                tr(context, '{local} y {pareja}', {
                  'local': local,
                  'pareja': partner,
                }),
              ),
              subtitle: const CopyText('Vínculo activo'),
            ),
            ListTile(
              leading: const Icon(Icons.calendar_today_outlined),
              title: const CopyText('Fecha de inicio de la relación'),
              subtitle: Text(
                anniversary == null
                    ? tr(context, 'Añadir al calendario como aniversario')
                    : dates.formatFullDate(anniversary),
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _editing ? null : () => _edit(anniversary),
            ),
            if (linkedAt != null)
              ListTile(
                leading: const Icon(Icons.link),
                title: const CopyText('Fecha de vinculación de los móviles'),
                subtitle: Text(dates.formatFullDate(linkedAt.toLocal())),
              ),
          ],
        ),
      );
    },
  );
}
