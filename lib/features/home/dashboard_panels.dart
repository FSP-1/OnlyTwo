import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../album/album_browser.dart';
import '../appearance/onlytwo_theme.dart';
import 'couple_dashboard_data.dart';

class DashboardDates extends StatelessWidget {
  const DashboardDates({
    super.key,
    required this.data,
    required this.today,
    this.onCalendar,
  });

  final CoupleDashboardData data;
  final DateTime today;
  final VoidCallback? onCalendar;

  @override
  Widget build(BuildContext context) {
    final appointment = data.nextAppointment(today);
    final anniversary = data.nextAnniversary(today);
    final locale = MaterialLocalizations.of(context);

    Widget dateRow(String name, DateTime day, IconData icon) {
      final remaining = day.difference(today).inDays;
      return ListTile(
        leading: Icon(icon),
        title: Text(name),
        subtitle: Text(locale.formatFullDate(day)),
        trailing: Text(
          tr(
            context,
            remaining == 0
                ? 'Hoy'
                : remaining == 1
                ? 'En 1 día'
                : 'En {n} días',
            {'n': locale.formatDecimal(remaining)},
          ),
        ),
        onTap: onCalendar,
      );
    }

    return _DashboardPanel(
      title: 'Próximas fechas',
      child: Column(
        children: [
          if (appointment != null)
            dateRow(
              appointment.details.title,
              appointment.details.day,
              Icons.event_outlined,
            ),
          if (anniversary != null)
            dateRow(
              tr(context, 'Aniversario'),
              anniversary,
              Icons.favorite_border,
            ),
          if (appointment == null && anniversary == null)
            const ListTile(title: CopyText('No hay fechas próximas.')),
        ],
      ),
    );
  }
}

class DashboardCounts extends StatelessWidget {
  const DashboardCounts({super.key, required this.data, this.onStatistics});

  final CoupleDashboardData data;
  final VoidCallback? onStatistics;

  @override
  Widget build(BuildContext context) {
    final stats = data.statistics;
    final locale = MaterialLocalizations.of(context);
    return _DashboardPanel(
      title: 'Resumen compartido',
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          for (final (label, value, icon) in [
            (
              'Recuerdos',
              locale.formatDecimal(stats.totalPhotos),
              Icons.photo_outlined,
            ),
            (
              'Entradas compartidas',
              locale.formatDecimal(stats.totalJournalEntries),
              Icons.menu_book_outlined,
            ),
            (
              'Metas completadas',
              '${locale.formatDecimal(stats.completedGoals)} / ${locale.formatDecimal(stats.goals)}',
              Icons.flag_outlined,
            ),
          ])
            TextButton.icon(
              onPressed: onStatistics,
              icon: Icon(icon),
              label: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(value), CopyText(label)],
              ),
            ),
        ],
      ),
    );
  }
}

class DashboardMemories extends StatelessWidget {
  const DashboardMemories({super.key, required this.data, this.onAlbum});

  final CoupleDashboardData data;
  final VoidCallback? onAlbum;

  @override
  Widget build(BuildContext context) => _DashboardPanel(
    title: 'Recuerdos recientes',
    child: data.recentPhotos.isEmpty
        ? const ListTile(title: CopyText('Todavía no hay fotos.'))
        : Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final photo in data.recentPhotos)
                InkWell(
                  onTap: () => openAlbumPhoto(context, photo, null),
                  child: SizedBox(
                    width: 92,
                    child: Column(
                      children: [
                        AspectRatio(
                          aspectRatio: 1,
                          child: albumImage(photo.image, fit: BoxFit.cover),
                        ),
                        Text(
                          albumPhotoTitle(context, photo),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              if (onAlbum != null)
                TextButton(
                  onPressed: onAlbum,
                  child: const CopyText('Ver Recuerdos'),
                ),
            ],
          ),
  );
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppearancePanel(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CopyText(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}
