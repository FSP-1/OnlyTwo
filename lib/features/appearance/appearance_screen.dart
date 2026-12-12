import 'package:material_ui/material_ui.dart';

import 'appearance_settings.dart';
import 'onlytwo_theme.dart';

const _palettes = {
  'Rosa': AppearanceSettings.defaultSeed,
  'Lavanda': Color(0xff7858aa),
  'Bosque': Color(0xff28705c),
  'Océano': Color(0xff255fa2),
  'Terracota': Color(0xffac5344),
};

class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key, required this.controller});
  final AppearanceController controller;

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  bool _saving = false;

  Future<void> _select(AppearanceSettings settings) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.controller.save(settings);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la apariencia.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _custom() async {
    final color = await showDialog<Color>(
      context: context,
      builder: (_) =>
          _CustomColorDialog(initialColor: widget.controller.settings.seed),
    );
    if (mounted && color != null) {
      await _select(widget.controller.settings.copyWith(seed: color));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final current = widget.controller.settings;
      final typography = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(title: const Text('Apariencia')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AppearancePanel(
              featured: true,
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Image.asset(
                    brandIconAsset,
                    width: 56,
                    height: 56,
                    filterQuality: FilterQuality.medium,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('OnlyTwo', style: typography.headlineSmall),
                        const SizedBox(height: 4),
                        Text(current.style.label, style: typography.bodyMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text('Estilo', style: typography.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final style in AppearanceStyle.values)
                  ChoiceChip(
                    key: ValueKey(style),
                    label: Text(style.label),
                    selected: current.style == style,
                    onSelected: _saving
                        ? null
                        : (_) => _select(current.copyWith(style: style)),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Paleta', style: typography.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final palette in _palettes.entries)
                  ChoiceChip(
                    label: Text(palette.key),
                    avatar: CircleAvatar(backgroundColor: palette.value),
                    selected:
                        palette.value.toARGB32() == current.seed.toARGB32(),
                    onSelected: _saving
                        ? null
                        : (_) => _select(current.copyWith(seed: palette.value)),
                  ),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _custom,
                  icon: const Icon(Icons.palette_outlined),
                  label: Text(
                    _palettes.values.any(
                          (color) =>
                              color.toARGB32() == current.seed.toARGB32(),
                        )
                        ? 'Color personalizado'
                        : '#${_hex(current.seed)}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Modo', style: typography.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (mode, label) in [
                  (ThemeMode.system, 'Del sistema'),
                  (ThemeMode.light, 'Claro'),
                  (ThemeMode.dark, 'Oscuro'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: current.mode == mode,
                    onSelected: _saving
                        ? null
                        : (_) => _select(current.copyWith(mode: mode)),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

String _hex(Color color) => (color.toARGB32() & 0xffffff)
    .toRadixString(16)
    .padLeft(6, '0')
    .toUpperCase();

class _CustomColorDialog extends StatefulWidget {
  const _CustomColorDialog({required this.initialColor});
  final Color initialColor;

  @override
  State<_CustomColorDialog> createState() => _CustomColorDialogState();
}

class _CustomColorDialogState extends State<_CustomColorDialog> {
  late final _controller = TextEditingController(
    text: _hex(widget.initialColor),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hex = _controller.text.trim().replaceFirst(RegExp(r'^#'), '');
    final color = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)
        ? Color(0xff000000 | int.parse(hex, radix: 16))
        : null;
    return AlertDialog(
      scrollable: true,
      title: const Text('Color personalizado'),
      content: TextField(
        controller: _controller,
        autocorrect: false,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          prefixText: '#',
          labelText: 'Color hexadecimal',
          errorText: color == null
              ? 'Introduce seis dígitos hexadecimales.'
              : null,
          suffixIcon: color == null ? null : Icon(Icons.circle, color: color),
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: color == null ? null : () => Navigator.pop(context, color),
          child: const Text('Aplicar color'),
        ),
      ],
    );
  }
}
