import 'package:material_ui/material_ui.dart';

import 'chat_message.dart';
import 'private_chat_controller.dart';

class ChatHistory extends StatelessWidget {
  const ChatHistory({super.key, required this.messages});

  static Widget live(PrivateChatController controller) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => ChatHistory(messages: controller.messages),
  );

  final List<ChatMessage> messages;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const Text('Aún no hay mensajes.');
    return SizedBox(
      height: 264,
      child: ListView.separated(
        primary: false,
        reverse: true,
        itemCount: messages.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final message = messages[messages.length - 1 - index];
          return _Bubble(message: message);
        },
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          decoration: BoxDecoration(
            color: message.incoming
                ? theme.colorScheme.surfaceContainerHigh
                : theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(message.text),
                const SizedBox(height: 4),
                Text(
                  '$date $time · $status',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
