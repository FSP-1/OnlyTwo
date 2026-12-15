import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../chat/chat_history.dart';
import '../chat/chat_search_button.dart';
import '../chat/chat_message.dart';
import '../chat/private_chat_controller.dart';
import '../chat/transport_session.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';

class WifiDirectScreen extends StatefulWidget {
  const WifiDirectScreen({
    super.key,
    required this.repository,
    this.privateChat = false,
    this.session,
  });

  final PairingRepository repository;
  final bool privateChat;
  final TransportSession? session;

  @override
  State<WifiDirectScreen> createState() => _WifiDirectScreenState();
}

class _WifiDirectScreenState extends State<WifiDirectScreen> {
  late final _chat = widget.privateChat
      ? PrivateChatController(widget.repository, ChatTransport.wifiDirect)
      : null;
  late final _model = _WifiDirectViewModel(widget.repository, _chat);
  int get _maxBytes => _chat?.maxTextBytes ?? maxWifiDirectPlaintextBytes;
  final _message = TextEditingController();

  PendingTransportSync? _sync;

  @override
  void initState() {
    super.initState();
    final session = widget.session;
    final chat = _chat;
    if (session != null && chat != null) {
      _sync = PendingTransportSync(
        repository: widget.repository,
        session: session,
        model: _model,
        chat: chat,
        isReady: () => _model.linked && _model.phase == _Phase.ready,
        isBusy: () => _model.busy,
        hasPending: chat.hasPendingAutomaticSync,
        synchronize: _model.synchronize,
      );
    }
    _model.initialize();
  }

  @override
  void dispose() {
    _sync?.dispose();
    _model.dispose();
    _chat?.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final error = chatTextError(_message.text, _maxBytes);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: CopyText(error)));
      return;
    }
    if (await _model.send(_message.text) && mounted) _message.clear();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        if (widget.privateChat) ChatSearchButton(repository: widget.repository),
        const HelpButton(HelpTopic.chat),
      ],
      title: CopyText(
        widget.privateChat ? 'Chat · Wi-Fi Direct' : 'Wi-Fi Direct',
      ),
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _model,
        builder: (context, _) {
          final canSetUp =
              _model.linked &&
              !_model.busy &&
              (_model.phase == _Phase.idle ||
                  _model.phase == _Phase.discovering);
          final setup = <Widget>[
            const CopyText(
              'Activa el Wi-Fi. Un móvil crea el grupo y el otro lo busca y se conecta.',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _model.busy ? null : _model.settings,
                  child: const CopyText('Ajustes Wi-Fi'),
                ),
                OutlinedButton(
                  onPressed: canSetUp ? _model.host : null,
                  child: const CopyText('Crear grupo'),
                ),
                OutlinedButton(
                  onPressed: canSetUp ? _model.discover : null,
                  child: const CopyText('Buscar móviles'),
                ),
                if (widget.session == null &&
                    _model.phase != _Phase.idle &&
                    (!widget.privateChat || _model.phase != _Phase.ready))
                  OutlinedButton(
                    onPressed: _model.busy ? null : _model.disconnect,
                    child: const CopyText('Desconectar'),
                  ),
              ],
            ),
          ];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!widget.privateChat)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: setup,
                )
              else if (_model.phase != _Phase.ready)
                ExpansionTile(
                  title: const CopyText('Configurar transporte'),
                  children: setup,
                ),
              if (widget.privateChat && _model.phase == _Phase.ready)
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: _model.busy ? null : _model.synchronize,
                      child: const CopyText('Sincronizar'),
                    ),
                    if (widget.session == null)
                      OutlinedButton(
                        onPressed: _model.busy ? null : _model.disconnect,
                        child: const CopyText('Desconectar'),
                      ),
                  ],
                ),
              if (_model.phase == _Phase.discovering) ...[
                const SizedBox(height: 16),
                DropdownButton<String>(
                  isExpanded: true,
                  hint: const CopyText('Móvil cercano'),
                  value: _model.selected,
                  items: [
                    for (final peer in _model.peers)
                      DropdownMenuItem(
                        value: peer.address,
                        child: Text(
                          peer.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _model.busy ? null : _model.select,
                ),
                FilledButton(
                  onPressed: !_model.busy && _model.selected != null
                      ? _model.connect
                      : null,
                  child: const CopyText('Conectar al grupo'),
                ),
              ],
              if (_chat != null) ...[
                const SizedBox(height: 16),
                ChatHistory.live(_chat),
              ],
              if (_model.phase == _Phase.ready) ...[
                const SizedBox(height: 16),
                ValueListenableBuilder(
                  valueListenable: _message,
                  builder: (context, value, _) => TextField(
                    controller: _message,
                    enabled: !_model.busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLines: 3,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(_maxBytes),
                    ],
                    decoration: InputDecoration(
                      labelText: tr(
                        context,
                        widget.privateChat ? 'Mensaje' : 'Texto de prueba',
                      ),
                      helperText: tr(context, '{n}/{max} caracteres', {
                        'n': value.text.characters.length,
                        'max': _maxBytes,
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _model.busy ? null : _send,
                  child: const CopyText('Enviar por Wi-Fi Direct'),
                ),
              ],
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(localizedTransportStatus(context, _model.status)),
              ),
              const SizedBox(height: 8),
              if (!widget.privateChat) ...[
                const CopyText('Último texto autenticado'),
                SelectableText(_model.received ?? '—'),
              ],
            ],
          );
        },
      ),
    ),
  );
}

enum _Phase { idle, discovering, connecting, ready }

class _Peer {
  const _Peer(this.address, this.name);

  final String address;
  final String name;

  String get label => address.length > 5
      ? '$name · ${address.substring(address.length - 5)}'
      : name;
}

class _WifiDirectViewModel extends ChangeNotifier {
  _WifiDirectViewModel(this._repository, this._chat) {
    _channel.setMethodCallHandler(_handleEvent);
  }

  static const _channel = MethodChannel('onlytwo/wifi_direct');

  final PairingRepository _repository;
  final PrivateChatController? _chat;
  _Phase phase = _Phase.idle;
  bool linked = false;
  bool busy = false;
  bool _disposed = false;
  int _connectionEpoch = 0;
  List<_Peer> peers = const [];
  String? selected;
  String? received;
  String status = 'Comprobando el vínculo…';

  Future<void> _handleEvent(MethodCall call) async {
    if (_disposed) return;
    if (call.arguments case {'phase': String name, 'status': String message}
        when call.method == 'state') {
      final next = _Phase.values
          .where((value) => value.name == name)
          .firstOrNull;
      if (next != null) {
        if (next == _Phase.idle) _resetConnection();
        phase = next;
        status = message;
        notifyListeners();
      }
    } else if (call.arguments case List<Object?> items
        when call.method == 'peers') {
      peers = [
        for (final item in items)
          if (item case {'address': String address, 'name': String name})
            _Peer(address, name),
      ]..sort((a, b) => a.label.compareTo(b.label));
      if (!peers.any((peer) => peer.address == selected)) selected = null;
      notifyListeners();
    } else if (call.arguments case String wire
        when call.method == 'received' && phase == _Phase.ready) {
      final epoch = _connectionEpoch;
      try {
        final chat = _chat;
        if (chat != null) {
          await chat.receive(wire, reply: (frame) => _submit(epoch, frame));
          return;
        }
        final text = await _repository.openWifiDirect(wire);
        if (!_disposed &&
            phase == _Phase.ready &&
            _connectionEpoch == epoch &&
            text != null) {
          received = text;
          notifyListeners();
        }
      } catch (_) {
        if (!_disposed && _connectionEpoch == epoch) {
          status = 'No se pudo verificar el mensaje recibido.';
          notifyListeners();
        }
      }
    }
  }

  Future<bool> initialize() => _perform('Comprobando el vínculo…', () async {
    await _chat?.refresh();
    linked = (await _repository.load()).stage == PairingStage.active;
    return linked
        ? 'Listo para configurar Wi-Fi Direct.'
        : 'Vincula los móviles en OnlyTwo antes de probar.';
  });

  Future<bool> settings() => _perform('Abriendo Ajustes…', () async {
    await _channel.invokeMethod<void>('settings');
    return 'Activa el Wi-Fi y vuelve a OnlyTwo.';
  });

  Future<bool> host() => _configure('host', 'Creando grupo…');
  Future<bool> discover() => _configure('discover', 'Iniciando búsqueda…');

  Future<bool> connect() {
    final address = selected;
    if (address == null) return Future.value(false);
    return _configure('connect', 'Conectando al grupo…', address);
  }

  Future<bool> _configure(String method, String pending, [String? address]) =>
      _perform(pending, () async {
        await _channel.invokeMethod<void>('permission');
        if (_disposed) return null;
        await _channel.invokeMethod<void>(method, address);
        return null;
      });

  void select(String? address) {
    selected = address;
    notifyListeners();
  }

  Future<bool> disconnect() => _perform('Desconectando…', () async {
    await _channel.invokeMethod<void>('stop');
    _resetConnection();
    return 'Wi-Fi Direct desconectado.';
  });

  void _resetConnection() {
    _connectionEpoch++;
    phase = _Phase.idle;
    peers = const [];
    selected = null;
    received = null;
  }

  Future<bool> send(
    String text,
  ) => _perform('Preparando el mensaje cifrado…', () async {
    final epoch = _connectionEpoch;
    Future<void> submit(String wire) => _submit(epoch, wire);

    final chat = _chat;
    if (chat == null) {
      await submit(await _repository.sealWifiDirect(text));
    } else {
      await chat.queueNearbyMessage(text, submit);
      return 'Mensaje guardado en la cola.';
    }
    return 'OnlyTwo escribió el mensaje en la conexión. Comprueba el texto en el otro móvil.';
  });

  Future<void> _submit(int epoch, String frame) async {
    if (_disposed || phase != _Phase.ready || epoch != _connectionEpoch) {
      throw const TransportException('La conexión cambió antes de enviar.');
    }
    await _channel.invokeMethod<void>('send', frame);
  }

  Future<bool> synchronize() =>
      _perform('Sincronizando por Wi-Fi Direct…', () async {
        final epoch = _connectionEpoch;
        await _chat!.synchronizeNearby((frame) => _submit(epoch, frame));
        return 'Sincronizando por Wi-Fi Direct…';
      });

  Future<bool> _perform(
    String pending,
    Future<String?> Function() action,
  ) async {
    if (busy) return false;
    busy = true;
    status = pending;
    notifyListeners();
    try {
      final message = await action();
      if (message != null) status = message;
      return true;
    } on TransportException catch (error) {
      status = error.message;
    } on PlatformException catch (error) {
      status =
          error.message ??
          'Android no pudo completar la operación Wi-Fi Direct.';
    } on MissingPluginException {
      status = 'La prueba de Wi-Fi Direct requiere Android.';
    } catch (_) {
      status = 'No se pudo acceder al transporte Wi-Fi Direct.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
    return false;
  }

  Future<void> _stopNative() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException {
      // The activity also closes the native connection when it stops.
    } on MissingPluginException {
      // Non-Android targets do not open Wi-Fi Direct connections.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _channel.setMethodCallHandler(null);
    unawaited(_stopNative());
    super.dispose();
  }
}
