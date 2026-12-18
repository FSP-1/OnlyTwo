import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import 'local_backup.dart';
import 'shared_history_pdf.dart';

class LocalBackupScreen extends StatefulWidget {
  const LocalBackupScreen({super.key, required this.repository});

  final PairingRepository repository;

  @override
  State<LocalBackupScreen> createState() => _LocalBackupScreenState();
}

class _LocalBackupScreenState extends State<LocalBackupScreen> {
  static const _documents = MethodChannel('onlytwo/backup_documents');
  bool _busy = false;
  String? _status;

  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    String? status;
    try {
      status = await action();
    } on PlatformException catch (error) {
      status = error.message ?? 'No se pudo acceder al archivo.';
    } on FormatException catch (error) {
      final message = error.message;
      status = switch (message) {
        'La contraseña es incorrecta o la copia está dañada.' ||
        'Selecciona una copia cifrada de OnlyTwo compatible.' ||
        'El tamaño de la copia no es válido.' ||
        'La copia supera el límite de 16 MiB.' => message,
        _ => 'Los datos de la copia no son compatibles.',
      };
    } catch (_) {
      status = 'No se pudo completar la operación con el archivo.';
    } finally {
      if (mounted) {
        setState(() {
          _status = status;
          _busy = false;
        });
      }
    }
  }

  Future<String?> _export() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Exportar un JSON legible?'),
        content: const Text(
          'Cualquiera que abra el archivo podrá leer su contenido.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const CopyText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const CopyText('Exportar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return null;
    final contents = utf8.encode(await widget.repository.exportHistory());
    return await _save('OnlyTwo-datos.json', contents)
        ? 'Exportación guardada.'
        : null;
  }

  Future<String?> _exportPdf() async {
    final snapshots = await widget.repository.loadHistorySnapshots();
    if (!mounted) return null;
    if (snapshots.isEmpty) return 'Todavía no hay historial para exportar.';

    final dates = MaterialLocalizations.of(context);
    final messages = Localizations.of<OnlyTwoLocalization>(
      context,
      OnlyTwoLocalization,
    )?.messages;
    var index = 0;
    final chosen = await showDialog<ArchivedRelationship>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: const CopyText('Exportar historial en PDF'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CopyText(
                'Cualquiera que abra el archivo podrá leer su contenido.',
              ),
              const SizedBox(height: 12),
              DropdownButton<int>(
                isExpanded: true,
                value: index,
                items: [
                  for (final (position, snapshot) in snapshots.indexed)
                    DropdownMenuItem(
                      value: position,
                      child: Text(
                        snapshot.capturedWhileActive
                            ? tr(context, 'Relación activa')
                            : '${tr(context, 'Relación archivada')} · ${dates.formatCompactDate(snapshot.endedAt)} ${dates.formatTimeOfDay(TimeOfDay.fromDateTime(snapshot.endedAt))}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) update(() => index = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const CopyText('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, snapshots[index]),
              child: const CopyText('Exportar PDF'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || chosen == null) return null;
    final pdf = await SharedHistoryPdf.build(
      chosen,
      translate: (label) => messages?[label] ?? label,
      formatDate: dates.formatCompactDate,
    );
    return await _save('OnlyTwo-historial.pdf', pdf) ? 'PDF guardado.' : null;
  }

  Future<String?> _createBackup() async {
    final password = await _askPassword(creating: true);
    if (!mounted || password == null) return null;
    final contents = await LocalBackup.encrypt(
      await widget.repository.exportHistory(),
      password,
    );
    return await _save('OnlyTwo-copia.otbackup', contents)
        ? 'Copia cifrada guardada.'
        : null;
  }

  Future<bool> _save(String name, Uint8List contents) async {
    if (contents.length > maxBackupFileBytes) {
      throw const FormatException('La copia supera el límite de 16 MiB.');
    }
    if (!mounted) return false;
    return await _documents.invokeMethod<bool>('save', {
          'name': name,
          'contents': contents,
        }) ==
        true;
  }

  Future<String?> _restore() async {
    final contents = await _documents.invokeMethod<Uint8List>('open');
    if (!mounted || contents == null) return null;
    final password = await _askPassword(creating: false);
    if (!mounted || password == null) return null;
    final decoded = await LocalBackup.decrypt(contents, password);
    if (!mounted) return null;
    final count = await widget.repository.restoreHistory(decoded);
    return switch (count) {
      0 => 'No hay relaciones nuevas que recuperar.',
      1 => 'Se recuperó 1 relación en el historial.',
      _ => 'Se recuperaron $count relaciones en el historial.',
    };
  }

  Future<String?> _askPassword({required bool creating}) => showDialog<String>(
    context: context,
    builder: (_) => _PasswordDialog(creating: creating),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Datos y copias'),
      actions: const [HelpButton(HelpTopic.backup)],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          leading: const Icon(Icons.picture_as_pdf_outlined),
          title: const CopyText('Exportar historial en PDF'),
          subtitle: const CopyText(
            'Documento del historial compartido de una relación.',
          ),
          onTap: _busy ? null : () => _run(_exportPdf),
        ),
        ListTile(
          leading: const Icon(Icons.file_download_outlined),
          title: const CopyText('Exportar datos en JSON'),
          subtitle: const Text(
            'Archivo legible con el contenido de tus relaciones.',
          ),
          onTap: _busy ? null : () => _run(_export),
        ),
        ListTile(
          leading: const Icon(Icons.lock_outline),
          title: const CopyText('Crear copia cifrada'),
          subtitle: const Text(
            'Guarda una copia local protegida con contraseña.',
          ),
          onTap: _busy ? null : () => _run(_createBackup),
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: const CopyText('Restaurar copia'),
          subtitle: const Text(
            'Añade las relaciones recuperadas al historial de solo lectura.',
          ),
          onTap: _busy ? null : () => _run(_restore),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_status case final status?)
          Semantics(liveRegion: true, child: CopyText(status)),
      ],
    ),
  );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.creating});

  final bool creating;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  String _password = '';
  String _confirmation = '';

  @override
  Widget build(BuildContext context) {
    final creating = widget.creating;
    final allowed = creating
        ? LocalBackup.validPassword(_password) && _password == _confirmation
        : _password.isNotEmpty;
    return AlertDialog(
      scrollable: true,
      title: Text(creating ? 'Contraseña de la copia' : 'Abrir copia cifrada'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (creating)
            const Text(
              'Usa al menos 12 caracteres. La necesitarás para recuperar la copia.',
            ),
          TextField(
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: tr(context, 'Contraseña')),
            onChanged: (value) => setState(() => _password = value),
          ),
          if (creating)
            TextField(
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: tr(context, 'Repetir contraseña'),
              ),
              onChanged: (value) => setState(() => _confirmation = value),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const CopyText('Cancelar'),
        ),
        FilledButton(
          onPressed: allowed ? () => Navigator.pop(context, _password) : null,
          child: Text(creating ? 'Cifrar y guardar' : 'Restaurar'),
        ),
      ],
    );
  }
}
