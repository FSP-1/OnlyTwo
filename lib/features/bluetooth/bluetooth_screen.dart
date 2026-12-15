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

class BluetoothScreen extends StatefulWidget {
  const BluetoothScreen({
    super.key,
    required this.repository,
    this.privateChat = false,
    this.session,
  });

  final PairingRepository repository;
  final bool privateChat;
  final TransportSession? session;

  @override
  State<BluetoothScreen> createState() => _BluetoothScreenState();
}

class _BluetoothScreenState extends State<BluetoothScreen> {
  late final _chat = widget.privateChat
      ? PrivateChatController(widget.repository, ChatTransport.bluetooth)
      : null;
  late final _model = _BluetoothViewModel(widget.repository, _chat);
  int get _maxBytes => _chat?.maxTextBytes ?? maxBluetoothPlaintextBytes;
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
        isReady: () =>
            _model.ready && _model.listening && _model.selected != null,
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
      title: CopyText(widget.privateChat ? 'Chat · Bluetooth' : 'Bluetooth'),
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _model,
        builder: (context, _) {
          final setup = <Widget>[
            const Text(
              'Empareja los móviles en Ajustes de Android. Activa la recepción '
              'en el otro móvil antes de enviar.',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _model.busy ? null : _model.settings,
                  child: const CopyText('Ajustes Bluetooth'),
                ),
                OutlinedButton(
                  onPressed: _model.ready && !_model.busy
                      ? _model.refreshDevices
                      : null,
                  child: const CopyText('Cargar dispositivos'),
                ),
                OutlinedButton(
                  onPressed: _model.ready && !_model.busy
                      ? _model.toggleListening
                      : null,
                  child: Text(
                    _model.listening
                        ? 'Detener recepción'
                        : 'Activar recepción',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButton<String>(
              isExpanded: true,
              hint: const CopyText('Dispositivo emparejado'),
              value: _model.selected,
              items: [
                for (final device in _model.devices)
                  DropdownMenuItem(
                    value: device.address,
                    child: Text(device.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _model.ready && !_model.busy ? _model.select : null,
            ),
            const SizedBox(height: 8),
          ];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.privateChat)
                ExpansionTile(
                  title: const CopyText('Configurar transporte'),
                  children: setup,
                )
              else
                ...setup,
              if (_chat != null) ...[
                ChatHistory.live(_chat),
                const SizedBox(height: 8),
              ],
              ValueListenableBuilder(
                valueListenable: _message,
                builder: (context, value, _) => TextField(
                  controller: _message,
                  enabled: _model.ready && !_model.busy,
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
                onPressed: _model.selected != null && !_model.busy
                    ? _send
                    : null,
                child: const CopyText('Enviar por Bluetooth'),
              ),
              const SizedBox(height: 16),
              if (widget.privateChat)
                OutlinedButton(
                  onPressed: _model.selected != null && !_model.busy
                      ? _model.synchronize
                      : null,
                  child: const CopyText('Sincronizar'),
                ),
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

class _BluetoothDevice {
  const _BluetoothDevice(this.address, this.name);

  final String address;
  final String name;

  String get label => address.length > 5
      ? '$name · ${address.substring(address.length - 5)}'
      : name;
}

class _BluetoothViewModel extends ChangeNotifier {
  _BluetoothViewModel(this._repository, this._chat) {
    _channel.setMethodCallHandler(_handleEvent);
  }

  static const _channel = MethodChannel('onlytwo/bluetooth');

  final PairingRepository _repository;
  final PrivateChatController? _chat;
  bool ready = false;
  bool busy = false;
  bool listening = false;
  bool _disposed = false;
  String status = 'Comprobando el vínculo…';
  String? received;
  String? selected;
  List<_BluetoothDevice> devices = const [];

  Future<void> _handleEvent(MethodCall call) async {
    if (_disposed) return;
    if (call.method == 'stopped' || call.method == 'listenerError') {
      listening = false;
      status = call.arguments is String
          ? call.arguments as String
          : 'Recepción detenida.';
      notifyListeners();
      return;
    }
    final wire = call.arguments;
    if (call.method != 'received' || wire is! String || !listening) return;
    try {
      final chat = _chat;
      if (chat != null) {
        final address = selected;
        await chat.receive(
          wire,
          reply: address == null ? null : (frame) => _submit(address, frame),
        );
        return;
      }
      final text = await _repository.openBluetooth(wire);
      if (!_disposed && listening && text != null) {
        received = text;
        notifyListeners();
      }
    } catch (_) {
      if (!_disposed) {
        status = 'No se pudo verificar el mensaje recibido.';
        notifyListeners();
      }
    }
  }

  Future<bool> initialize() => _perform('Comprobando el vínculo…', () async {
    await _chat?.refresh();
    ready = (await _repository.load()).stage == PairingStage.active;
    return ready
        ? 'Listo para configurar Bluetooth.'
        : 'Vincula los móviles en OnlyTwo antes de probar.';
  });

  Future<bool> settings() => _perform('Abriendo Ajustes…', () async {
    await _channel.invokeMethod<void>('settings');
    return 'Al volver, carga los dispositivos emparejados.';
  });

  Future<bool> refreshDevices() => _perform(
    'Consultando dispositivos…',
    () async {
      final previous = selected;
      selected = null;
      devices = const [];
      await _channel.invokeMethod<void>('permission');
      final paired = await _channel.invokeListMethod<Object?>('devices') ?? [];
      devices = [
        for (final item in paired)
          if (item case {'address': String address, 'name': String name})
            _BluetoothDevice(address, name),
      ]..sort((a, b) => a.label.compareTo(b.label));
      if (devices.any((device) => device.address == previous)) {
        selected = previous;
      }
      return devices.isEmpty
          ? 'Empareja el otro móvil en Ajustes de Android.'
          : 'Dispositivos emparejados disponibles.';
    },
  );

  void select(String? address) {
    selected = address;
    notifyListeners();
  }

  Future<bool> toggleListening() =>
      _perform('Configurando la recepción…', () async {
        if (listening) {
          await _channel.invokeMethod<void>('stopListening');
          listening = false;
          return 'Recepción detenida.';
        }
        await _channel.invokeMethod<void>('permission');
        if (_disposed) return '';
        await _channel.invokeMethod<void>('listen');
        listening = true;
        return 'Recepción activa.';
      });

  Future<bool> send(
    String text,
  ) => _perform('Enviando por Bluetooth…', () async {
    final address = selected;
    if (address == null) {
      throw const TransportException('Selecciona el móvil de destino.');
    }
    Future<void> submit(String wire) => _submit(address, wire);

    final chat = _chat;
    if (chat == null) {
      await submit(await _repository.sealBluetooth(text));
    } else {
      await chat.queueNearbyMessage(text, submit);
      return 'Mensaje guardado en la cola.';
    }
    return 'El otro socket recibió los bytes. Comprueba el texto en el otro móvil.';
  });

  Future<void> _submit(String address, String frame) async {
    if (_disposed) throw const TransportException('La pantalla se cerró.');
    await _channel.invokeMethod<void>('send', {
      'address': address,
      'frame': frame,
    });
  }

  Future<bool> synchronize() =>
      _perform('Sincronizando por Bluetooth…', () async {
        final address = selected;
        if (address == null) {
          throw const TransportException('Selecciona el móvil de destino.');
        }
        await _chat!.synchronizeNearby((frame) => _submit(address, frame));
        return 'Sincronizando por Bluetooth…';
      });

  Future<bool> _perform(
    String pending,
    Future<String> Function() action,
  ) async {
    if (busy) return false;
    busy = true;
    status = pending;
    notifyListeners();
    try {
      status = await action();
      return true;
    } on TransportException catch (error) {
      status = error.message;
    } on PlatformException catch (error) {
      status =
          error.message ?? 'Android no pudo completar la operación Bluetooth.';
    } on MissingPluginException {
      status = 'La prueba Bluetooth requiere Android.';
    } catch (_) {
      status = 'No se pudo acceder al transporte Bluetooth.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
    return false;
  }

  Future<void> _stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException {
      // The activity also closes the native sockets when it stops.
    } on MissingPluginException {
      // Non-Android targets do not open Bluetooth sockets.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _channel.setMethodCallHandler(null);
    unawaited(_stop());
    super.dispose();
  }
}
