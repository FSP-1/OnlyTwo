import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import 'package:flutter/services.dart';

class SmsProbeScreen extends StatefulWidget {
  const SmsProbeScreen({super.key});

  @override
  State<SmsProbeScreen> createState() => _SmsProbeScreenState();
}

class _SmsProbeScreenState extends State<SmsProbeScreen> {
  final _model = _SmsProbeViewModel();
  final _destination = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _destination.dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('OnlyTwo · Prueba SMS')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _model,
          builder: (context, _) => Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Mantén la cobertura telefónica y esta pantalla '
                  'abierta en ambos móviles.',
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _model.busy ? null : _model.enableSms,
                  child: const CopyText('Habilitar permisos SMS'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _destination,
                  keyboardType: TextInputType.phone,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Número del otro móvil'),
                    hintText: '+34600123456',
                  ),
                  validator: (value) =>
                      _SmsProbeViewModel.validDestination(value?.trim() ?? '')
                      ? null
                      : 'Introduce un número con prefijo internacional.',
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _model.busy
                      ? null
                      : () {
                          if (_form.currentState!.validate()) {
                            _model.send(_destination.text.trim());
                          }
                        },
                  child: const Text('Enviar SMS de prueba'),
                ),
                const SizedBox(height: 8),
                const CopyText('Cada envío usa un SMS y puede tener coste.'),
                const SizedBox(height: 16),
                Text(_model.status),
                const SizedBox(height: 8),
                Text('Último código recibido: ${_model.received ?? '—'}'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SmsProbeViewModel extends ChangeNotifier {
  _SmsProbeViewModel() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'received' && call.arguments is String) {
        received = call.arguments as String;
        notifyListeners();
      }
    });
  }

  static const _channel = MethodChannel('onlytwo/sms_probe');

  static bool validDestination(String value) =>
      RegExp(r'^\+[1-9][0-9]{6,14}$').hasMatch(value);

  bool busy = false;
  String status = 'Listo para iniciar la prueba.';
  String? received;
  bool _disposed = false;

  Future<void> enableSms() => _run('Solicitando permisos…', () async {
    await _channel.invokeMethod<void>('enable');
    return 'Permisos SMS concedidos.';
  });

  Future<void> send(String destination) => _run('Enviando SMS…', () async {
    final code = await _channel.invokeMethod<String>('send', destination);
    return 'Android confirmó el envío de $code. Comprueba el otro móvil.';
  });

  Future<void> _run(String pending, Future<String> Function() action) async {
    if (busy) return;
    busy = true;
    status = pending;
    notifyListeners();
    try {
      status = await action();
    } on PlatformException catch (error) {
      status = error.message ?? 'Android no pudo completar la operación.';
    } on MissingPluginException {
      status = 'La prueba SMS requiere la APK de depuración de Android.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _channel.setMethodCallHandler(null);
    super.dispose();
  }
}
