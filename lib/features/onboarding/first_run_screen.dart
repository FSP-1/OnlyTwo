import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../help/app_help.dart';
import '../identity/local_identity_repository.dart';
import '../identity/profile_editor.dart';

class FirstRunScreen extends StatefulWidget {
  const FirstRunScreen({
    super.key,
    required this.repository,
    required this.profile,
    required this.onProfileSaved,
    required this.onFinished,
  });

  final LocalIdentityRepository repository;
  final LocalProfile profile;
  final ValueChanged<LocalProfile> onProfileSaved;
  final void Function(LocalProfile profile, bool linkNow) onFinished;

  @override
  State<FirstRunScreen> createState() => _FirstRunScreenState();
}

class _FirstRunScreenState extends State<FirstRunScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _finish(bool linkNow) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profile = await widget.repository.finishTutorial();
      if (mounted) widget.onFinished(profile, linkNow);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo guardar el avance.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.profile.setup == ProfileSetup.profile;
    return Scaffold(
      appBar: AppBar(
        title: CopyText(
          creating ? 'Crea tu perfil' : 'Cómo vincular los móviles',
        ),
        actions: [
          HelpButton(creating ? HelpTopic.settings : HelpTopic.pairing),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: creating
              ? [
                  const CopyText(
                    'Añade tu nombre, tu fecha de nacimiento y, si quieres, una foto.',
                  ),
                  const SizedBox(height: 16),
                  ProfileEditor(
                    repository: widget.repository,
                    profile: widget.profile,
                    onboarding: true,
                    onSaved: widget.onProfileSaved,
                  ),
                ]
              : [
                  const PairingGuide(),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : () => _finish(true),
                    child: const CopyText('Ir a vincular'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => _finish(false),
                    child: const CopyText('Empezar desde Inicio'),
                  ),
                  if (_error case final error?) CopyText(error),
                ],
        ),
      ),
    );
  }
}
