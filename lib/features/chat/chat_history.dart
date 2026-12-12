import 'package:material_ui/material_ui.dart';

import '../appearance/appearance_settings.dart';
import '../appearance/onlytwo_theme.dart';
import '../appearance/retro_icon.dart';
import '../couple/couple_activity.dart';
import 'chat_message.dart';
import 'private_chat_controller.dart';

class ChatHistory extends StatelessWidget {
  const ChatHistory({
    super.key,
    required this.messages,
    this.activity = const CoupleActivity(),
    this.onReaction,
    this.archivedReactions = const {},
    this.height = 264,
  });

  static Widget live(PrivateChatController controller) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => ChatHistory(
      messages: controller.messages,
      activity: controller.activity,
      onReaction: controller.react,
    ),
  );

  final List<ChatMessage> messages;
  final Map<String, CoupleReaction> archivedReactions;
  final double? height;
  final CoupleActivity activity;
  final Future<void> Function(String, CoupleReaction)? onReaction;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const Text('Aún no hay mensajes.');
    return SizedBox(
      height: height,
      child: ListView.separated(
        primary: false,
        reverse: true,
        itemCount: messages.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final message = messages[messages.length - 1 - index];
          final react = onReaction;
          return _Bubble(
            message: message,
            reaction:
                archivedReactions[message.id] ??
                activity.reactionFor(message.id, incoming: message.incoming),
            onReaction: react != null && message.incoming
                ? (reaction) => react(message.id, reaction)
                : null,
          );
        },
      ),
    );
  }
}

class _ReactionBadge extends StatelessWidget {
  const _ReactionBadge(this.reaction);

  final CoupleReaction reaction;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 40,
    height: 24,
    child: Align(
      alignment: Alignment.centerRight,
      child: reaction == CoupleReaction.none
          ? (VisualStyle.of(context) == AppearanceStyle.retro
                ? RetroIcon(
                    RetroGlyph.reaction,
                    color: Theme.of(context).colorScheme.onSurface,
                    size: 18,
                  )
                : const Icon(Icons.add_reaction_outlined, size: 18))
          : Text(reaction.emoji, semanticsLabel: reaction.label),
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.reaction,
    this.onReaction,
  });

  final ChatMessage message;
  final CoupleReaction reaction;
  final Future<void> Function(CoupleReaction)? onReaction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final retro = VisualStyle.of(context) == AppearanceStyle.retro;
    final colors = theme.colorScheme;
    final fill = message.incoming
        ? colors.surfaceContainerHigh
        : colors.primaryContainer;
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatCompactDate(message.localTime);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(message.localTime),
      alwaysUse24HourFormat: true,
    );
    final status = switch (message.state) {
      ChatMessageState.received => 'Recibido',
      ChatMessageState.unconfirmed => 'Sin confirmación local',
      ChatMessageState.submitted => 'Aceptado por el transporte',
      ChatMessageState.delivered => 'Entregado',
    };
    return Align(
      alignment: message.incoming
          ? Alignment.centerLeft
          : Alignment.centerRight,
      child: FractionallySizedBox(
        widthFactor: .86,
        alignment: message.incoming
            ? Alignment.centerLeft
            : Alignment.centerRight,
        child: DecoratedBox(
          decoration: retro
              ? ShapeDecoration(
                  color: fill,
                  shape: PixelBorder(
                    side: BorderSide(
                      color: message.incoming ? colors.outline : colors.primary,
                      width: 2,
                    ),
                  ),
                )
              : BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(14),
                ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(message.text),
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4, right: 6),
                        child: Text(
                          '$date $time · $status',
                          style: retro
                              ? theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: pixelFont,
                                  fontSize: 8,
                                  height: 1.65,
                                  color: message.incoming
                                      ? colors.onSurface
                                      : colors.onPrimaryContainer,
                                )
                              : theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                    if (onReaction != null)
                      PopupMenuButton<CoupleReaction>(
                        padding: EdgeInsets.zero,
                        tooltip: 'Reaccionar',
                        child: _ReactionBadge(reaction),
                        onSelected: (choice) async {
                          try {
                            await onReaction!(choice);
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'No se pudo guardar la reacción.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        itemBuilder: (_) => [
                          for (final choice in CoupleReaction.values)
                            if (choice != CoupleReaction.none ||
                                reaction != CoupleReaction.none)
                              PopupMenuItem(
                                value: choice,
                                child: Text(
                                  choice == CoupleReaction.none
                                      ? choice.label
                                      : '${choice.emoji}  ${choice.label}',
                                ),
                              ),
                        ],
                      )
                    else if (reaction != CoupleReaction.none)
                      _ReactionBadge(reaction),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
