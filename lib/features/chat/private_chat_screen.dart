import 'dart:async';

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
import 'chat_search_button.dart';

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
  late StreamSubscription<RelationshipChange> _changes;

  @override
  void initState() {
    super.initState();
    _changes = widget.repository.changes.listen((_) {
      if (mounted) _reload();
    });
  }

  @override
  void didUpdateWidget(PrivateChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      unawaited(_changes.cancel());
      _changes = widget.repository.changes.listen((_) {
        if (mounted) _reload();
      });
      _chat = _load();
    }
  }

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
      _queueStatus = null;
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
    unawaited(_changes.cancel());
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
      actions: [
        ChatSearchButton(repository: widget.repository),
        PopupMenuButton<ChatTransport>(
          tooltip: tr(context, 'Configurar transporte'),
          onSelected: _open,
          itemBuilder: (_) => const [
            if (kDebugMode)
              PopupMenuItem(value: ChatTransport.sms, child: Text('SMS')),
            PopupMenuItem(
              value: ChatTransport.bluetooth,
              child: Text('Bluetooth'),
            ),
            PopupMenuItem(
              value: ChatTransport.wifiDirect,
              child: Text('Wi-Fi Direct'),
            ),
          ],
        ),
        const HelpButton(HelpTopic.chat),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder(
        future: _chat,
        builder: (context, snapshot) {
          final chat = snapshot.data;
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: _reload,
                child: const CopyText('Reintentar'),
              ),
            );
          }
          if (chat == null) return const LinearProgressIndicator();
          if (!chat.active) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: CopyText(
                'Vincula los móviles en OnlyTwo para iniciar el chat.',
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ChatHistory(
                    messages: chat.messages,
                    activity: chat.activity,
                    height: null,
                    onReaction: widget.repository.setChatReaction,
                  ),
                ),
                if (_queueStatus != null)
                  Semantics(liveRegion: true, child: CopyText(_queueStatus!)),
                ValueListenableBuilder(
                  valueListenable: _draft,
                  builder: (context, value, _) => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _draft,
                          enabled: !_saving,
                          minLines: 1,
                          maxLines: 3,
                          maxLength: ChatTransport.wifiDirect.maxTextBytes,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            labelText: tr(context, 'Escribe un mensaje…'),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr(context, 'Enviar mensaje'),
                        icon: const Icon(Icons.send_outlined),
                        onPressed: _saving || value.text.trim().isEmpty
                            ? null
                            : _queue,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
