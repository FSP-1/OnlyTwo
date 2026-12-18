typedef YearStatistics = ({int appointments, int photos, int journalEntries});

class RelationshipStatistics {
  const RelationshipStatistics({
    required this.byYear,
    required this.goals,
    required this.completedGoals,
  });

  factory RelationshipStatistics.fromDates({
    required Iterable<DateTime> appointments,
    required Iterable<DateTime> photos,
    required Iterable<DateTime> journalEntries,
    required int goals,
    required int completedGoals,
  }) {
    final byYear = <int, YearStatistics>{};
    void count(
      Iterable<DateTime> dates,
      YearStatistics Function(YearStatistics) add,
    ) {
      for (final date in dates) {
        byYear[date.year] = add(byYear[date.year] ?? emptyYear);
      }
    }

    count(
      appointments,
      (year) => (
        appointments: year.appointments + 1,
        photos: year.photos,
        journalEntries: year.journalEntries,
      ),
    );
    count(
      photos,
      (year) => (
        appointments: year.appointments,
        photos: year.photos + 1,
        journalEntries: year.journalEntries,
      ),
    );
    count(
      journalEntries,
      (year) => (
        appointments: year.appointments,
        photos: year.photos,
        journalEntries: year.journalEntries + 1,
      ),
    );

    return RelationshipStatistics(
      byYear: Map.unmodifiable(byYear),
      goals: goals,
      completedGoals: completedGoals,
    );
  }

  static const emptyYear = (appointments: 0, photos: 0, journalEntries: 0);

  final Map<int, YearStatistics> byYear;
  final int goals;
  final int completedGoals;

  int get totalPhotos =>
      byYear.values.fold(0, (total, year) => total + year.photos);
  int get totalJournalEntries =>
      byYear.values.fold(0, (total, year) => total + year.journalEntries);

  YearStatistics forYear(int year) => byYear[year] ?? emptyYear;
}
