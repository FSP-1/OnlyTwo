import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../../core/security/sensitive_clipboard.dart';

import '../album/shared_album_screen.dart';
import '../chat/chat_history.dart';
import '../goals/shared_goals_screen.dart';
import '../journal/couple_journal_screen.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../timeline/relationship_timeline_screen.dart';

String _closedAt(BuildContext context, ArchivedRelationship archive) {
  final localizations = MaterialLocalizations.of(context);
  final date = localizations.formatCompactDate(archive.endedAt);
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(archive.endedAt),
    alwaysUse24HourFormat: Localizations.localeOf(context).languageCode == 'es',
  );
  return '$date · $time';
}

String _closureSource(ArchivedRelationship archive) {
  if (archive.capturedWhileActive) return 'Copia de un vínculo activo';
  if (archive.imported) return 'Relación cerrada, recuperada de una copia';
  return archive.endedLocally
      ? 'Desvinculada en este móvil'
      : 'Desvinculada por la otra persona';
}

class ArchivedRelationshipsScreen extends StatelessWidget {
  const ArchivedRelationshipsScreen({
    super.key,
    required this.archives,
    required this.revocationNotice,
  });

  final List<ArchivedRelationship> archives;
  final Future<String> Function(String) revocationNotice;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Relaciones archivadas'),
      actions: const [HelpButton(HelpTopic.archives)],
    ),
    body: archives.isEmpty
        ? const Center(child: CopyText('Todavía no hay relaciones archivadas.'))
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: archives.length,
            itemBuilder: (context, index) {
              final archive = archives[index];
              return Card(
                child: ListTile(
                  key: ValueKey(archive.relationshipId),
                  leading: const Icon(Icons.archive_outlined),
                  title: Text(_closedAt(context, archive)),
                  subtitle: CopyText(_closureSource(archive)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _ArchivedRelationshipScreen(
                        archive: archive,
                        revocationNotice: revocationNotice,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
  );
}

class _ArchivedRelationshipScreen extends StatelessWidget {
  const _ArchivedRelationshipScreen({
    required this.archive,
    required this.revocationNotice,
  });

  final ArchivedRelationship archive;
  final Future<String> Function(String) revocationNotice;

  Future<void> _copyNotice(BuildContext context) async {
    String message;
    try {
      final code = await revocationNotice(archive.relationshipId);
      if (!context.mounted) return;
      await SensitiveClipboard.copy(code);
      message = 'Aviso de desvinculación copiado.';
    } catch (_) {
      message = 'No se pudo copiar el aviso de desvinculación.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: CopyText(message)));
    }
  }

  Widget _section(
    BuildContext context,
    String title,
    IconData icon,
    WidgetBuilder builder,
  ) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right),
    onTap: () =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: builder)),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Relación archivada'),
      actions: const [HelpButton(HelpTopic.archives)],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          leading: const Icon(Icons.lock_outline),
          title: Text(_closedAt(context, archive)),
          subtitle: Text(
            '${tr(context, _closureSource(archive))} · ${tr(context, 'Solo lectura')}',
          ),
        ),
        const Divider(),
        if (archive.messages.isNotEmpty)
          _section(
            context,
            'Conversación archivada',
            Icons.chat_bubble_outline,
            (_) => Scaffold(
              appBar: AppBar(
                title: const CopyText('Conversación archivada'),
                actions: const [HelpButton(HelpTopic.archives)],
              ),
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ChatHistory(
                    messages: archive.messages,
                    archivedReactions: archive.reactions,
                    height: null,
                  ),
                ),
              ),
            ),
          ),
        _section(
          context,
          'Línea del tiempo',
          Icons.timeline,
          (_) =>
              RelationshipTimelineScreen.archived(milestones: archive.timeline),
        ),
        if (archive.photos.isNotEmpty || !archive.albumOrganization.isEmpty)
          _section(
            context,
            'Álbum archivado',
            Icons.photo_library_outlined,
            (_) => ArchivedAlbumScreen(
              photos: archive.photos,
              organization: archive.albumOrganization,
            ),
          ),
        if (archive.journal.isNotEmpty)
          _section(
            context,
            'Diario archivado',
            Icons.menu_book_outlined,
            (_) => CoupleJournalScreen.archived(
              entries: archive.journal,
              photos: archive.photos,
            ),
          ),
        if (archive.goals.isNotEmpty)
          _section(
            context,
            'Metas archivadas',
            Icons.flag_outlined,
            (_) => SharedGoalsScreen.archived(goals: archive.goals),
          ),
        const Divider(),
        if (archive.endedLocally)
          ListTile(
            leading: const Icon(Icons.copy_outlined),
            title: const CopyText('Copiar aviso de desvinculación'),
            onTap: () => _copyNotice(context),
          ),
        ExpansionTile(
          title: const CopyText('Identificadores del vínculo'),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          childrenPadding: const EdgeInsets.all(16),
          children: [
            const CopyText('Identificador de relación'),
            SelectableText(archive.relationshipId),
            const SizedBox(height: 8),
            const CopyText('Instalación anterior'),
            SelectableText(archive.peerId),
          ],
        ),
      ],
    ),
  );
}
