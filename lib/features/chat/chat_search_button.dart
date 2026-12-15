import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../pairing/pairing_repository.dart';
import 'chat_history.dart';
import 'chat_message.dart';

class ChatSearchButton extends StatelessWidget {
  const ChatSearchButton({super.key, required this.repository});

  final PairingRepository repository;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.search),
    tooltip: tr(context, 'Buscar en el chat'),
    onPressed: () async {
      final conversation = repository.loadChat();
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _ChatSearch(conversation: conversation),
      );
    },
  );
}

class _ChatSearch extends StatefulWidget {
  const _ChatSearch({required this.conversation});

  final Future<List<ChatMessage>> conversation;

  @override
  State<_ChatSearch> createState() => _ChatSearchState();
}

class _ChatSearchState extends State<_ChatSearch> {
  String _query = '';

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: .85,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      autofocus: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: tr(context, 'Buscar en el chat'),
                      ),
                      onChanged: (value) => setState(() {
                        _query = value.trim().toLowerCase();
                      }),
                    ),
                  ),
                  IconButton(
                    tooltip: tr(context, 'Cerrar'),
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: FutureBuilder(
                  future: widget.conversation,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const CopyText(
                        'No se pudo abrir la conversación.',
                      );
                    }
                    if (!snapshot.hasData) {
                      return const LinearProgressIndicator();
                    }
                    if (_query.isEmpty) return const SizedBox.shrink();
                    final matches = snapshot.requireData
                        .where(
                          (message) =>
                              message.text.toLowerCase().contains(_query),
                        )
                        .toList();
                    if (matches.isEmpty) {
                      return const CopyText('No hay mensajes que coincidan.');
                    }
                    return ChatHistory(
                      key: const ValueKey('chat-search-results'),
                      messages: matches,
                      height: null,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
