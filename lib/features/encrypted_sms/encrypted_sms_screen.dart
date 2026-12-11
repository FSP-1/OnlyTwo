import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/chat_history.dart';
import '../chat/chat_message.dart';
import '../chat/private_chat_controller.dart';
import '../pairing/pairing_repository.dart';

class EncryptedSmsScreen extends StatefulWidget {
  const EncryptedSmsScreen({
    super.key,
    required this.repository,
    this.privateChat = false,
  });

  final PairingRepository repository;
  final bool privateChat;

  @override
  State<EncryptedSmsScreen> createState() => _EncryptedSmsScreenState();
}

class _EncryptedSmsScreenState extends State<EncryptedSmsScreen> {
  late final _chat = widget.privateChat
      ? PrivateChatController(widget.repository, ChatTransport.sms)
      : null;
  late final _model = _EncryptedSmsViewModel(widget.repository, _chat);
  int get _maxBytes => _chat?.maxTextBytes ?? maxSmsPlaintextBytes;
  final _form = GlobalKey<FormState>();
  final _destination = TextEditingController();
  final _message = TextEditingController();

  @override
  void initState() {
    super.initState();
    _model.initialize();
  }

  @override
  void dispose() {
    _model.dispose();
    _chat?.dispose();
    _destination.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    if (await _model.send(_destination.text.trim(), _message.text) && mounted) {
      _message.clear();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.privateChat ? 'Chat · SMS cifrado' : 'SMS cifrado'),
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _model,
        builder: (context, _) => Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.privateChat
                    ? 'Mantén el chat por SMS abierto en ambos móviles. Cada mensaje o acuse usa un SMS y puede tener coste.'
                    : 'Usa texto de prueba y mantén esta pantalla abierta en ambos móviles. '
                          'Cada envío usa un SMS y puede tener coste.',
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _model.ready && !_model.busy ? _model.enable : null,
                child: const Text('Habilitar permisos SMS'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _destination,
                enabled: _model.ready && !_model.busy,
                keyboardType: TextInputType.phone,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Número del otro móvil',
                ),
                validator: (value) =>
                    _EncryptedSmsViewModel.destinationPattern.hasMatch(
                      value?.trim() ?? '',
                    )
                    ? null
                    : 'Introduce un número con prefijo internacional.',
              ),
              const SizedBox(height: 8),
              if (_chat != null) ...[
                ChatHistory.live(_chat),
                const SizedBox(height: 8),
              ],
              ValueListenableBuilder(
                valueListenable: _message,
                builder: (context, value, _) => TextFormField(
                  controller: _message,
                  enabled: _model.ready && !_model.busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: widget.privateChat
                        ? 'Mensaje'
                        : 'Texto de prueba',
                    helperText:
                        '${utf8.encode(value.text).length}/$_maxBytes bytes UTF-8',
                  ),
                  validator: (value) {
                    final bytes = utf8.encode(value ?? '').length;
                    return bytes == 0 || bytes > _maxBytes
                        ? 'Escribe entre 1 y $_maxBytes bytes de texto.'
                        : null;
                  },
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _model.ready && !_model.busy ? _send : null,
                child: const Text('Enviar SMS cifrado'),
              ),
              const SizedBox(height: 16),
              if (widget.privateChat)
                OutlinedButton(
                  onPressed: _model.ready && !_model.busy
                      ? () => _model.synchronize(_destination.text.trim())
                      : null,
                  child: const Text('Sincronizar por SMS'),
                ),
              Semantics(liveRegion: true, child: Text(_model.status)),
              const SizedBox(height: 8),
              if (!widget.privateChat) ...[
                const Text('Último texto autenticado'),
                SelectableText(_model.received ?? '—'),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _EncryptedSmsViewModel extends ChangeNotifier {
  _EncryptedSmsViewModel(this._repository, this._chat) {
    _channel.setMethodCallHandler((call) async {
      final frame = call.arguments;
      if (_disposed || call.method != 'received' || frame is! String) return;
      try {
        final chat = _chat;
        if (chat != null) {
          await chat.receive(frame);
          return;
        }
        final plaintext = await _repository.openSms(frame);
        if (!_disposed && plaintext != null) {
          received = plaintext;
          notifyListeners();
        }
      } catch (_) {
        if (!_disposed) {
          status = 'No se pudo verificar el SMS recibido.';
          notifyListeners();
        }
      }
    });
  }

  static const _channel = MethodChannel('onlytwo/encrypted_sms');
  static final destinationPattern = RegExp(r'^\+[1-9][0-9]{6,14}$');

  final PairingRepository _repository;
  final PrivateChatController? _chat;
  bool ready = false;
  bool busy = false;
  bool _disposed = false;
  String status = 'Comprobando el vínculo…';
  String? received;

  Future<bool> initialize() => _perform('Comprobando el vínculo…', () async {
    await _chat?.refresh();
    ready = (await _repository.load()).stage == PairingStage.active;
    return ready
        ? 'Listo para la prueba.'
        : 'Vincula los móviles antes de probar.';
  });

  Future<bool> enable() => _perform('Solicitando permisos…', () async {
    await _channel.invokeMethod<void>('enable');
    return 'Permisos SMS concedidos.';
  });

  Future<bool> send(String destination, String text) => _perform(
    'Preparando el SMS cifrado…',
    () async {
      Future<void> submit(String frame) => _submit(destination, frame);

      final chat = _chat;
      if (chat == null) {
        await submit(await _repository.sealSms(text));
      } else {
        await chat.send(text, submit);
      }
      return 'Android confirmó el envío. Comprueba el texto en el otro móvil.';
    },
  );

  Future<void> _submit(String destination, String frame) async {
    if (_disposed) throw const TransportException('La pantalla se cerró.');
    await _channel.invokeMethod<void>('send', {
      'destination': destination,
      'frame': frame,
    });
  }

  Future<bool> synchronize(String destination) =>
      _perform('Sincronizando por SMS…', () async {
        if (!destinationPattern.hasMatch(destination)) {
          throw const TransportException(
            'Introduce un número con prefijo internacional.',
          );
        }
        return PrivateChatController.syncStatus(
          await _chat!.synchronize((frame) => _submit(destination, frame)),
        );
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
      status = error.message ?? 'Android no pudo completar la operación.';
    } on MissingPluginException {
      status = 'Usa la APK de depuración de Android.';
    } catch (_) {
      status = 'No se pudo acceder al transporte cifrado.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    _channel.setMethodCallHandler(null);
    super.dispose();
  }
}
