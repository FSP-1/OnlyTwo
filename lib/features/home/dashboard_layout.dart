import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

enum DashboardBlock {
  mood('Cómo estamos'),
  calendar('Próximas fechas'),
  statistics('Resumen compartido'),
  memories('Recuerdos recientes');

  const DashboardBlock(this.label);
  final String label;
}

class DashboardLayout {
  const DashboardLayout({
    this.order = DashboardBlock.values,
    this.hidden = const {},
  });

  final List<DashboardBlock> order;
  final Set<DashboardBlock> hidden;

  static const _key = 'onlytwo.dashboard.layout';
  static const _storage = FlutterSecureStorage();

  static Future<DashboardLayout> load() async {
    try {
      final stored = await _storage.read(key: _key);
      if ((stored == null ? null : jsonDecode(stored)) case [
        List<Object?> order,
        List<Object?> hidden,
      ]) {
        final known = {
          for (final block in DashboardBlock.values) block.name: block,
        };
        return DashboardLayout(
          order: {
            ...order.map((name) => known[name]).nonNulls,
            ...DashboardBlock.values,
          }.toList(),
          hidden: hidden.map((name) => known[name]).nonNulls.toSet(),
        );
      }
    } on Exception {
      return const DashboardLayout();
    }
    return const DashboardLayout();
  }

  Future<void> save() => _storage.write(
    key: _key,
    value: jsonEncode([
      order.map((block) => block.name).toList(),
      hidden.map((block) => block.name).toList(),
    ]),
  );
}

Future<DashboardLayout?> editDashboardLayout(
  BuildContext context,
  DashboardLayout current,
) {
  final order = current.order.toList();
  final hidden = {...current.hidden};
  return showDialog<DashboardLayout>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const CopyText('Personalizar Inicio'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < order.length; index++)
              Builder(
                builder: (context) {
                  final block = order[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: CopyText(block.label),
                    leading: Checkbox(
                      value: !hidden.contains(block),
                      semanticLabel: tr(context, block.label),
                      onChanged: (show) => update(() {
                        if (show == true) {
                          hidden.remove(block);
                        } else {
                          hidden.add(block);
                        }
                      }),
                    ),
                    trailing: IconButton(
                      tooltip: tr(context, 'Subir bloque'),
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: index == 0
                          ? null
                          : () => update(() {
                              order.removeAt(index);
                              order.insert(index - 1, block);
                            }),
                    ),
                  );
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
            onPressed: () => Navigator.pop(
              context,
              DashboardLayout(order: order, hidden: hidden),
            ),
            child: const CopyText('Guardar'),
          ),
        ],
      ),
    ),
  );
}
