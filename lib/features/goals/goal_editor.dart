import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import 'shared_goal.dart';

typedef GoalDraft = ({String title, GoalPlanning planning});

class GoalEditor extends StatefulWidget {
  const GoalEditor({
    super.key,
    this.goal,
    required this.wish,
    this.initialTitle = '',
  });

  final SharedGoal? goal;
  final String initialTitle;
  final bool wish;

  @override
  State<GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<GoalEditor> {
  late String _title = widget.goal?.details.title ?? widget.initialTitle;
  late final GoalPlanning _initial =
      widget.goal?.details.planning ?? defaultGoalPlanning;
  late GoalCategory _category = _initial.category;
  late bool _highPriority = _initial.highPriority;
  late bool _wish = widget.goal == null ? widget.wish : _initial.wish;
  late DateTime? _due = _initial.due;

  Future<void> _pickDue() async {
    final due = _due;
    final initial = due == null
        ? DateTime.now()
        : DateTime(due.year, due.month, due.day);
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: tr(context, 'Fecha límite'),
    );
    if (date != null && mounted) setState(() => _due = date);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = utf8.encode(_title.trim()).length;
    final label = switch ((widget.goal != null, _wish)) {
      (false, false) => 'Nueva meta',
      (false, true) => 'Nuevo deseo',
      (true, false) => 'Editar meta',
      (true, true) => 'Editar deseo',
    };
    return AlertDialog(
      scrollable: true,
      title: CopyText(label),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            initialValue: _title,
            decoration: InputDecoration(
              labelText: tr(context, 'Título'),
              counterText: '$bytes / $maxGoalTitleBytes bytes',
              errorText: bytes > maxGoalTitleBytes
                  ? tr(context, 'El título es demasiado largo.')
                  : null,
            ),
            onChanged: (value) => setState(() => _title = value),
          ),
          const SizedBox(height: 8),
          DropdownButton<GoalCategory>(
            isExpanded: true,
            value: _category,
            items: [
              for (final category in GoalCategory.values)
                DropdownMenuItem(
                  value: category,
                  child: CopyText(category.label),
                ),
            ],
            onChanged: (category) {
              if (category != null) setState(() => _category = category);
            },
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const CopyText('Alta prioridad'),
            value: _highPriority,
            onChanged: (value) =>
                setState(() => _highPriority = value ?? false),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const CopyText('Guardar como deseo'),
            value: _wish,
            onChanged: (value) => setState(() => _wish = value ?? false),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: _pickDue,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  _due == null
                      ? tr(context, 'Fecha límite')
                      : MaterialLocalizations.of(context)
                            .formatCompactDate(_due!),
                ),
              ),
              if (_due != null)
                IconButton(
                  onPressed: () => setState(() => _due = null),
                  tooltip: tr(context, 'Quitar fecha límite'),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const CopyText('Cancelar'),
        ),
        FilledButton(
          onPressed: bytes == 0 || bytes > maxGoalTitleBytes
              ? null
              : () {
                  final draft = (
                    title: _title,
                    planning: (
                      category: _category,
                      highPriority: _highPriority,
                      wish: _wish,
                      due: _due,
                    ),
                  );
                  Navigator.pop(context, draft);
                },
          child: const CopyText('Guardar'),
        ),
      ],
    );
  }
}
