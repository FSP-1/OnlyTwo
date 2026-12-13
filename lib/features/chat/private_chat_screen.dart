import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../bluetooth/bluetooth_screen.dart';
import '../couple/couple_activity.dart';
import '../encrypted_sms/encrypted_sms_screen.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../wifi_direct/wifi_direct_screen.dart';
import 'chat_history.dart';
import 'chat_message.dart';

class PrivateChatScreen extends StatefulWidget {
  const PrivateChatScreen({
    super.key,
    required this.repository,
    this.onTransport,
  });

  final PairingRepository repository;
  final ValueChanged<ChatTransport>? onTransport;

  @override
  State<PrivateChatScreen> createState() => _PrivateChatScreenState();
}

class _PrivateChatScreenState extends State<PrivateChatScreen> {
  late Future<
    ({bool active, List<ChatMessage> messages, CoupleActivity activity})
  >
  _chat = _load();
  final _draft = TextEditingController();
  bool _saving = false;
  String? _queueStatus;

  Future<void> _queue() async {
    setState(() {
      _saving = true;
      _queueStatus = null;
    });
    try {
      await widget.repository.enqueueChatMessage(_draft.text);
      if (!mounted) return;
      _draft.clear();
      _queueStatus = 'Mensaje guardado en la cola.';
      _reload();
    } on TransportException catch (error) {
      _queueStatus = error.message;
    } catch (_) {
      _queueStatus = 'No se pudo guardar el mensaje.';
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<({bool active, List<ChatMessage> messages, CoupleActivity activity})>
  _load() async {
    final view = await widget.repository.load();
    final messages = await widget.repository.loadChat();
    final activity = await widget.repository.loadCoupleActivity();
    return (
      active: view.stage == PairingStage.active,
      messages: messages,
      activity: activity,
    );
  }

  Future<void> _open(ChatTransport transport) async {
    final select = widget.onTransport;
    if (select != null) {
      select(transport);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => switch (transport) {
          ChatTransport.sms => EncryptedSmsScreen(
            repository: widget.repository,
            privateChat: true,
          ),
          ChatTransport.bluetooth => BluetoothScreen(
            repository: widget.repository,
            privateChat: true,
          ),
          ChatTransport.wifiDirect => WifiDirectScreen(
            repository: widget.repository,
            privateChat: true,
          ),
        },
      ),
    );
    if (mounted) _reload();
  }

  void _reload() {
    final next = _load();
    setState(() {
      _chat = next;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Chat privado'),
      actions: const [HelpButton(HelpTopic.chat)],
    ),
    body: SafeArea(
      child: FutureBuilder(
        future: _chat,
        builder: (context, snapshot) {
          final chat = snapshot.data;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator()
              else if (snapshot.hasError) ...[
                const CopyText('No se pudo abrir la conversación.'),
                OutlinedButton(
                  onPressed: _reload,
                  child: const CopyText('Reintentar'),
                ),
              ] else if (chat?.active != true)
                const Text(
                  'Vincula los móviles en OnlyTwo para iniciar el chat.',
                )
              else ...[
                ChatHistory(
                  messages: chat!.messages,
                  activity: chat.activity,
                  onReaction: (id, reaction) async {
                    await widget.repository.setChatReaction(id, reaction);
                    if (mounted) _reload();
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _draft,
                  enabled: !_saving,
                  maxLines: 2,
                  maxLength: ChatTransport.wifiDirect.maxTextBytes,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Mensaje para enviar después'),
                  ),
                ),
                OutlinedButton(
                  onPressed: _saving ? null : _queue,
                  child: const CopyText('Guardar en cola'),
                ),
                if (_queueStatus != null)
                  Semantics(liveRegion: true, child: Text(_queueStatus!)),
                const SizedBox(height: 16),
                CopyText(
                  'Elegir transporte',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (kDebugMode)
                      OutlinedButton(
                        onPressed: () => _open(ChatTransport.sms),
                        child: const Text('SMS'),
                      ),
                    OutlinedButton(
                      onPressed: () => _open(ChatTransport.bluetooth),
                      child: const Text('Bluetooth'),
                    ),
                    OutlinedButton(
                      onPressed: () => _open(ChatTransport.wifiDirect),
                      child: const Text('Wi-Fi Direct'),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}
