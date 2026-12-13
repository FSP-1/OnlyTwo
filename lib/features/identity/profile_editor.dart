import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../../core/device/local_photo_picker.dart';
import 'local_identity_repository.dart';

class ProfileEditor extends StatefulWidget {
  const ProfileEditor({
    super.key,
    required this.repository,
    required this.profile,
    this.onboarding = false,
    this.onSaved,
    this.afterSaved,
  });

  final LocalIdentityRepository repository;
  final LocalProfile profile;
  final bool onboarding;
  final ValueChanged<LocalProfile>? onSaved;
  final Future<void> Function()? afterSaved;

  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.displayName);
  late DateTime? _birthday = widget.profile.birthday;
  late Uint8List? _photo = widget.profile.photo;
  bool _busy = false;
  String? _status;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    setState(() => _busy = true);
    try {
      final photo = await LocalPhotoPicker.pick();
      if (mounted && photo != null) setState(() => _photo = photo);
    } catch (_) {
      if (mounted) setState(() => _status = 'No se pudo elegir la foto.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final selected = _birthday;
    final value = await showDatePicker(
      context: context,
      initialDate: selected == null
          ? DateTime(today.year - 20, today.month, today.day)
          : DateTime(selected.year, selected.month, selected.day),
      firstDate: DateTime(1900),
      lastDate: today,
      initialDatePickerMode: DatePickerMode.year,
      helpText: tr(context, 'Fecha de nacimiento'),
      cancelText: tr(context, 'Cancelar'),
      confirmText: tr(context, 'Aceptar'),
      fieldLabelText: tr(context, 'Fecha de nacimiento'),
    );
    if (mounted && value != null) {
      setState(() => _birthday = LocalProfile.civilDate(value));
    }
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (widget.onboarding && _birthday == null) {
      setState(() => _status = 'Selecciona tu fecha de nacimiento.');
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final profile = await widget.repository.saveProfile(
        _name.text,
        birthday: _birthday,
        photo: _photo,
      );
      if (!mounted) return;
      _name.text = profile.displayName;
      await widget.afterSaved?.call();
      if (!mounted) return;
      if (!widget.onboarding) setState(() => _status = 'Perfil guardado.');
      widget.onSaved?.call(profile);
    } catch (_) {
      if (mounted) setState(() => _status = 'No se pudo guardar el perfil.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final birthday = _birthday;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: CircleAvatar(
              radius: 34,
              backgroundImage: _photo == null ? null : MemoryImage(_photo!),
              child: _photo == null
                  ? const Icon(Icons.person_outline, size: 32)
                  : null,
            ),
          ),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  onPressed: _busy ? null : _pickPhoto,
                  child: CopyText(
                    _photo == null ? 'Añadir foto' : 'Cambiar foto',
                  ),
                ),
                if (_photo != null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() => _photo = null),
                    child: const CopyText('Quitar foto'),
                  ),
              ],
            ),
          ),
          TextFormField(
            controller: _name,
            enabled: !_busy,
            decoration: InputDecoration(
              labelText: tr(context, 'Nombre del perfil'),
            ),
            textCapitalization: TextCapitalization.words,
            validator: (value) {
              final name = (value ?? '').trim();
              if (name.isEmpty) return 'Escribe tu nombre.';
              return !LocalProfile.isValidName(name)
                  ? 'Usa hasta 40 caracteres en una línea.'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickDate,
            icon: const Icon(Icons.cake_outlined),
            label: Text(
              birthday == null
                  ? tr(context, 'Elegir fecha de nacimiento')
                  : tr(context, 'Nacimiento · {fecha}', {
                      'fecha': MaterialLocalizations.of(context)
                          .formatCompactDate(birthday),
                    }),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: CopyText(widget.onboarding ? 'Continuar' : 'Guardar perfil'),
          ),
          if (_status case final status?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(liveRegion: true, child: CopyText(status)),
            ),
        ],
      ),
    );
  }
}
