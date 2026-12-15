import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import 'couple_activity.dart';

typedef EmotionalChoice = ({
  CoupleMood mood,
  String note,
  CoupleGesture? gesture,
});

IconData moodIcon(CoupleMood mood) => switch (mood) {
  CoupleMood.none => Icons.do_not_disturb_on_outlined,
  CoupleMood.happy => Icons.sentiment_satisfied_alt_outlined,
  CoupleMood.calm => Icons.spa_outlined,
  CoupleMood.talk => Icons.chat_bubble_outline,
  CoupleMood.hardDay => Icons.favorite_border,
  CoupleMood.space => Icons.dark_mode_outlined,
  CoupleMood.inLove => Icons.favorite_outline,
  CoupleMood.tired => Icons.bedtime_outlined,
  CoupleMood.sad => Icons.sentiment_dissatisfied_outlined,
  CoupleMood.worried => Icons.psychology_outlined,
  CoupleMood.angry => Icons.mood_bad_outlined,
  CoupleMood.missYou => Icons.person_search_outlined,
};

IconData gestureIcon(CoupleGesture gesture) => switch (gesture) {
  CoupleGesture.heart => Icons.favorite_border,
  CoupleGesture.hug => Icons.diversity_1_outlined,
  CoupleGesture.kiss => Icons.waving_hand_outlined,
  CoupleGesture.thinking => Icons.chat_bubble_outline,
};

class EmotionalConnectionSheet extends StatefulWidget {
  const EmotionalConnectionSheet({
    super.key,
    required this.mood,
    required this.note,
  });

  final CoupleMood mood;
  final String note;

  @override
  State<EmotionalConnectionSheet> createState() =>
      _EmotionalConnectionSheetState();
}

class _EmotionalConnectionSheetState extends State<EmotionalConnectionSheet> {
  late CoupleMood _mood = widget.mood;
  late String _note = widget.note;

  @override
  Widget build(BuildContext context) {
    final bytes = _mood == CoupleMood.none
        ? 0
        : utf8.encode(_note.trim()).length;
    final tooLong = bytes > maxMoodNoteBytes;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: .85,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              CopyText(
                '¿Cómo te sientes hoy?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final mood in CoupleMood.values)
                    ChoiceChip(
                      avatar: Icon(moodIcon(mood), size: 18),
                      label: CopyText(mood.label),
                      selected: _mood == mood,
                      onSelected: (_) => setState(() => _mood = mood),
                    ),
                ],
              ),
              if (_mood != CoupleMood.none) ...[
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: _note,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Nota del estado (opcional)'),
                    counterText: '$bytes / $maxMoodNoteBytes bytes',
                    errorText: tooLong
                        ? tr(context, 'La nota del estado es demasiado larga.')
                        : null,
                  ),
                  onChanged: (value) => setState(() => _note = value),
                ),
              ],
              const SizedBox(height: 8),
              FilledButton(
                onPressed: tooLong
                    ? null
                    : () => Navigator.pop<EmotionalChoice>(context, (
                        mood: _mood,
                        note: _mood == CoupleMood.none ? '' : _note.trim(),
                        gesture: null,
                      )),
                child: const CopyText('Guardar estado'),
              ),
              const Divider(height: 28),
              CopyText(
                'Pequeños gestos',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final gesture in CoupleGesture.values)
                    OutlinedButton.icon(
                      icon: Icon(gestureIcon(gesture)),
                      label: CopyText(gesture.label),
                      onPressed: () => Navigator.pop<EmotionalChoice>(context, (
                        mood: widget.mood,
                        note: widget.note,
                        gesture: gesture,
                      )),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
