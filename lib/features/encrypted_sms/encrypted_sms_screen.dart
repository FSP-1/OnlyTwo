import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../pairing/pairing_repository.dart';

class EncryptedSmsScreen extends StatefulWidget {
  const EncryptedSmsScreen({super.key, required this.repository});

  final PairingRepository repository;

  @override
  State<EncryptedSmsScreen> createState() => _EncryptedSmsScreenState();
}

class _EncryptedSmsScreenState extends State<EncryptedSmsScreen> {
  late final _model = _EncryptedSmsViewModel(widget.repository);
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
    appBar: AppBar(title: const Text('SMS cifrado')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _model,
        builder: (context, _) => Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Usa texto de prueba y mantén esta pantalla abierta en ambos móviles. '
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
              ValueListenableBuilder(
                valueListenable: _message,
                builder: (context, value, _) => TextFormField(
                  controller: _message,
                  enabled: _model.ready && !_model.busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Texto de prueba',
                    helperText:
                        '${utf8.encode(value.text).length}/$maxSmsPlaintextBytes bytes UTF-8',
                  ),
                  validator: (value) {
                    final bytes = utf8.encode(value ?? '').length;
                    return bytes == 0 || bytes > maxSmsPlaintextBytes
                        ? 'Escribe entre 1 y $maxSmsPlaintextBytes bytes de texto.'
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
              Semantics(liveRegion: true, child: Text(_model.status)),
              const SizedBox(height: 8),
              const Text('Último texto autenticado'),
              SelectableText(_model.received ?? '—'),
            ],
          ),
        ),
      ),
    ),
  );
}

class _EncryptedSmsViewModel extends ChangeNotifier {
  _EncryptedSmsViewModel(this._repository) {
    _channel.setMethodCallHandler((call) async {
      final frame = call.arguments;
      if (_disposed || call.method != 'received' || frame is! String) return;
      try {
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
  bool ready = false;
  bool busy = false;
  bool _disposed = false;
  String status = 'Comprobando el vínculo…';
  String? received;

  Future<bool> initialize() => _perform('Comprobando el vínculo…', () async {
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
      final frame = await _repository.sealSms(text);
      if (_disposed) return '';
      await _channel.invokeMethod<void>('send', {
        'destination': destination,
        'frame': frame,
      });
      return 'Android confirmó el envío. Comprueba el texto en el otro móvil.';
    },
  );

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
    } on SmsTransportException catch (error) {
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
