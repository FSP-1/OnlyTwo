import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'relationship_statistics.dart';

class RelationshipStatisticsScreen extends StatefulWidget {
  const RelationshipStatisticsScreen({
    super.key,
    required this.repository,
    this.clock = DateTime.now,
  });

  final PairingRepository repository;
  final DateTime Function() clock;

  @override
  State<RelationshipStatisticsScreen> createState() =>
      _RelationshipStatisticsScreenState();
}

class _RelationshipStatisticsScreenState
    extends State<RelationshipStatisticsScreen>
    with RelationshipUpdates<RelationshipStatisticsScreen> {
  late Future<RelationshipStatistics?> _statistics = widget.repository
      .loadRelationshipStatistics();
  late int _year = widget.clock().year;

  @override
  void initState() {
    super.initState();
    watchRelationship(widget.repository, _refresh);
  }

  Future<void> _refresh() async {
    final next = widget.repository.loadRelationshipStatistics();
    setState(() {
      _statistics = next;
    });
    try {
      await next;
    } catch (_) {
      // The view offers a retry.
    }
  }

  Widget _metric(String label, int value, IconData icon) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: CopyText(label),
      trailing: Text(
        MaterialLocalizations.of(context).formatDecimal(value),
        style: Theme.of(context).textTheme.titleLarge,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const CopyText('Estadísticas de pareja')),
    body: SafeArea(
      child: FutureBuilder<RelationshipStatistics?>(
        future: _statistics,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: _refresh,
                child: const CopyText('Reintentar'),
              ),
            );
          }
          final statistics = snapshot.data;
          if (statistics == null) {
            return Center(
              child: snapshot.connectionState == ConnectionState.waiting
                  ? const CircularProgressIndicator()
                  : const CopyText(
                      'Vincula los móviles para ver las estadísticas.',
                    ),
            );
          }
          final years = {
            widget.clock().year,
            _year,
            ...statistics.byYear.keys,
          }.toList()..sort((a, b) => b.compareTo(a));
          final yearly = statistics.forYear(_year);
          final dates = MaterialLocalizations.of(context);
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: CopyText(
                        'Resumen anual',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    DropdownButton<int>(
                      value: _year,
                      items: [
                        for (final year in years)
                          DropdownMenuItem(
                            value: year,
                            child: Text(dates.formatYear(DateTime(year))),
                          ),
                      ],
                      onChanged: (year) {
                        if (year != null) setState(() => _year = year);
                      },
                    ),
                  ],
                ),
                _metric(
                  'Citas del año',
                  yearly.appointments,
                  Icons.event_outlined,
                ),
                _metric('Fotos del año', yearly.photos, Icons.photo_outlined),
                _metric(
                  'Entradas compartidas del año',
                  yearly.journalEntries,
                  Icons.menu_book_outlined,
                ),
                const SizedBox(height: 16),
                CopyText(
                  'Progreso total de metas',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          tr(context, '{hechas} de {total} metas', {
                            'hechas': dates.formatDecimal(
                              statistics.completedGoals,
                            ),
                            'total': dates.formatDecimal(statistics.goals),
                          }),
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: statistics.goals == 0
                              ? 0
                              : statistics.completedGoals / statistics.goals,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
