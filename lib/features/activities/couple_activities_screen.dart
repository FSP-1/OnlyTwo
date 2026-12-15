import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../goals/goal_editor.dart';
import '../journal/journal_editor_page.dart';
import '../pairing/pairing_repository.dart';
import 'couple_prompts.dart';

class CoupleActivitiesScreen extends StatefulWidget {
  const CoupleActivitiesScreen({
    super.key,
    required this.repository,
    this.clock = DateTime.now,
  });

  final PairingRepository repository;
  final DateTime Function() clock;

  @override
  State<CoupleActivitiesScreen> createState() => _CoupleActivitiesScreenState();
}

class _CoupleActivitiesScreenState extends State<CoupleActivitiesScreen> {
  late final _day = widget.clock();
  int _offset = 0;
  bool _saving = false;

  Future<void> _addGoal(String title) async {
    final draft = await showDialog<GoalDraft>(
      context: context,
      builder: (_) => GoalEditor(wish: false, initialTitle: title),
    );
    if (!mounted || draft == null) return;
    setState(() => _saving = true);
    String message;
    try {
      await widget.repository.saveGoal(draft.title, planning: draft.planning);
      message = draft.planning.wish
          ? 'Deseo añadido.'
          : 'Actividad añadida a Metas.';
    } on TransportException catch (error) {
      message = error.message;
    } catch (_) {
      message = 'No se pudo actualizar la lista de metas.';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: CopyText(message)));
  }

  @override
  Widget build(BuildContext context) {
    final prompt = tr(context, coupleQuestionFor(_day, offset: _offset));
    return Scaffold(
      appBar: AppBar(title: const CopyText('Preguntas y actividades')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CopyText(
                      _offset == 0
                          ? 'Pregunta del día'
                          : 'Pregunta para conversar',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(prompt, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton(
                          onPressed: () => JournalEditorPage.open(
                            context,
                            widget.repository,
                            initialTitle: prompt,
                          ),
                          child: const CopyText('Responder para compartir'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => JournalEditorPage.open(
                            context,
                            widget.repository,
                            initialTitle: prompt,
                            localOnly: true,
                          ),
                          icon: const Icon(Icons.lock_outline),
                          label: const CopyText('Responder en privado'),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _offset = (_offset + 1) % coupleQuestions.length;
                          }),
                          child: const CopyText('Otra pregunta'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            CopyText(
              'Actividades de pareja',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            for (final activity in coupleActivities)
              Card(
                child: ListTile(
                  title: CopyText(activity.title),
                  subtitle: CopyText(activity.detail),
                  trailing: IconButton(
                    tooltip: tr(context, 'Añadir actividad a Metas'),
                    icon: const Icon(Icons.add_task_outlined),
                    onPressed: _saving
                        ? null
                        : () => _addGoal(tr(context, activity.title)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
