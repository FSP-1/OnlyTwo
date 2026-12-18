import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../../core/navigation/home_navigation.dart';
import '../pairing/pairing_repository.dart';
import 'shared_item_link.dart';
import 'shared_item_navigation.dart';

class ItemLinksButton extends StatelessWidget {
  const ItemLinksButton({
    super.key,
    required this.repository,
    required this.item,
  });

  final PairingRepository repository;
  final SharedItem item;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.link),
    tooltip: tr(context, 'Elementos vinculados'),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) =>
          _ItemLinksDialog(repository: repository, initialItem: item),
    ),
  );
}

typedef _ItemLinks = ({
  List<DatedSharedItem> linked,
  List<DatedSharedItem> available,
});

enum _LinkOrder {
  ascending('Nombre A–Z'),
  descending('Nombre Z–A'),
  newest('Fecha más reciente'),
  oldest('Fecha más antigua');

  const _LinkOrder(this.label);
  final String label;
}

class _ItemLinksDialog extends StatefulWidget {
  const _ItemLinksDialog({required this.repository, required this.initialItem});
  final PairingRepository repository;
  final SharedItem initialItem;

  @override
  State<_ItemLinksDialog> createState() => _ItemLinksDialogState();
}

class _ItemLinksDialogState extends State<_ItemLinksDialog> {
  static const _storage = FlutterSecureStorage();
  static const _helpKey = 'onlytwo.item_links.help_seen';

  late final SharedItem _item = widget.initialItem;
  late Future<_ItemLinks> _links = widget.repository.loadItemLinks(_item.ref);
  final _search = TextEditingController();
  SharedItemKind? _kind;
  _LinkOrder _order = _LinkOrder.ascending;
  bool _helpOpen = false;
  bool _helpTouched = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _showFirstHelp();
  }

  Future<void> _showFirstHelp() async {
    try {
      if (await _storage.read(key: _helpKey) != null || !mounted) return;
      if (!_helpTouched) setState(() => _helpOpen = true);
      await _storage.write(key: _helpKey, value: 'true');
    } on Exception {
      // The help button also works when local preferences are unavailable.
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _title(String title, SharedItemKind kind) =>
      title.isEmpty ? tr(context, kind.label) : title;

  IconData _icon(SharedItemKind kind) => switch (kind) {
    SharedItemKind.calendar => Icons.event_outlined,
    SharedItemKind.goal => Icons.flag_outlined,
    SharedItemKind.photo => Icons.photo_outlined,
    SharedItemKind.journal => Icons.menu_book_outlined,
  };

  String _group(SharedItemKind kind) => switch (kind) {
    SharedItemKind.calendar => 'Citas',
    SharedItemKind.goal => 'Metas',
    SharedItemKind.photo => 'Fotos',
    SharedItemKind.journal => 'Diario',
  };

  String _searchKey(String text) {
    const accents = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
    };
    var result = text.toLowerCase();
    for (final entry in accents.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    return result;
  }

  List<DatedSharedItem> _visible(List<DatedSharedItem> items) {
    final query = _searchKey(_search.text.trim());
    return items
        .where(
          (item) =>
              (_kind == null || item.ref.kind == _kind) &&
              _searchKey(_title(item.title, item.ref.kind)).contains(query),
        )
        .toList()
      ..sort((a, b) {
        if (_order == _LinkOrder.newest || _order == _LinkOrder.oldest) {
          final first = a.date;
          final second = b.date;
          if (first == null && second != null) return 1;
          if (first != null && second == null) return -1;
          if (first != null && second != null) {
            final dateOrder = _order == _LinkOrder.newest
                ? second.compareTo(first)
                : first.compareTo(second);
            if (dateOrder != 0) return dateOrder;
          }
        }
        final first = _searchKey(_title(a.title, a.ref.kind));
        final second = _searchKey(_title(b.title, b.ref.kind));
        final nameOrder = _order == _LinkOrder.descending
            ? second.compareTo(first)
            : first.compareTo(second);
        return nameOrder == 0 ? a.ref.id.compareTo(b.ref.id) : nameOrder;
      });
  }

  Future<void> _change(DatedSharedItem item, bool linked) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.setItemLink(_item.ref, item.ref, linked: linked);
    } on TransportException catch (error) {
      _error = error.message;
    } catch (_) {
      _error = 'No se pudo actualizar el vínculo.';
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _links = widget.repository.loadItemLinks(_item.ref);
        });
      }
    }
  }

  Widget _row(DatedSharedItem item, {required bool linked}) {
    final colors = Theme.of(context).colorScheme;
    final date = item.date;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: colors.secondaryContainer,
        foregroundColor: colors.onSecondaryContainer,
        child: Icon(_icon(item.ref.kind), size: 19),
      ),
      title: Text(
        _title(item.title, item.ref.kind),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: date == null
          ? null
          : Text(MaterialLocalizations.of(context).formatCompactDate(date)),
      onTap: !linked || _saving
          ? null
          : () => openSharedItem(context, widget.repository, item.ref),
      trailing: IconButton(
        tooltip: tr(context, linked ? 'Quitar vínculo' : 'Vincular elemento'),
        icon: Icon(
          linked ? Icons.link_off : Icons.add_link,
          color: colors.primary,
        ),
        onPressed: _saving ? null : () => _change(item, !linked),
      ),
    );
  }

  Widget _section(
    String label,
    List<DatedSharedItem> items, {
    required bool linked,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: CopyText(label, style: theme.textTheme.titleSmall),
        ),
        if (items.isEmpty)
          CopyText(
            linked && _search.text.trim().isEmpty && _kind == null
                ? 'Todavía no hay vínculos.'
                : 'No hay resultados.',
          ),
        for (final kind in SharedItemKind.values)
          if (items.any((item) => item.ref.kind == kind))
            Card(
              color: theme.colorScheme.surfaceContainerHigh,
              margin: const EdgeInsets.only(bottom: 8),
              child: ExpansionTile(
                key: ValueKey((linked, kind, _kind)),
                initiallyExpanded: true,
                leading: Icon(_icon(kind)),
                title: CopyText(_group(kind)),
                children: [
                  for (final item in items)
                    if (item.ref.kind == kind) _row(item, linked: linked),
                ],
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      title: Row(
        children: [
          CircleAvatar(
            backgroundColor: colors.primaryContainer,
            foregroundColor: colors.onPrimaryContainer,
            child: Icon(_icon(_item.ref.kind)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _title(_item.title, _item.ref.kind),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: tr(context, _helpOpen ? 'Ocultar ayuda' : 'Mostrar ayuda'),
            icon: Icon(_helpOpen ? Icons.help : Icons.help_outline),
            onPressed: () => setState(() {
              _helpTouched = true;
              _helpOpen = !_helpOpen;
            }),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        height: 480,
        child: FutureBuilder<_ItemLinks>(
          future: _links,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(() {
                    _links = widget.repository.loadItemLinks(_item.ref);
                  }),
                  child: const CopyText('Reintentar'),
                ),
              );
            }
            final links = snapshot.data;
            if (links == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return ListView(
              children: [
                if (_helpOpen)
                  Card(
                    color: colors.secondaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: CopyText(
                        'Conecta citas, metas, fotos y entradas del diario. Toca el icono de enlace para añadir. Toca un elemento vinculado para ver sus enlaces.',
                        style: TextStyle(color: colors.onSecondaryContainer),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    labelText: tr(context, 'Buscar por nombre'),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: tr(context, 'Limpiar búsqueda'),
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(_search.clear),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const CopyText('Todos los tipos'),
                      selected: _kind == null,
                      onSelected: (_) => setState(() => _kind = null),
                    ),
                    for (final kind in SharedItemKind.values)
                      if (kind != _item.ref.kind)
                        ChoiceChip(
                          label: CopyText(_group(kind)),
                          selected: _kind == kind,
                          onSelected: (_) => setState(
                            () => _kind = _kind == kind ? null : kind,
                          ),
                        ),
                  ],
                ),
                DropdownButton<_LinkOrder>(
                  isExpanded: true,
                  value: _order,
                  icon: const Icon(Icons.sort),
                  items: [
                    for (final order in _LinkOrder.values)
                      DropdownMenuItem(
                        value: order,
                        child: CopyText(order.label),
                      ),
                  ],
                  onChanged: (order) {
                    if (order != null) setState(() => _order = order);
                  },
                ),
                if (_error case final error?) CopyText(error),
                _section(
                  'Elementos vinculados',
                  _visible(links.linked),
                  linked: true,
                ),
                _section(
                  'Disponibles para vincular',
                  _visible(links.available),
                  linked: false,
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => HomeNavigation.goHome(context),
          icon: const Icon(Icons.home_outlined),
          label: const CopyText('Ir a Inicio'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const CopyText('Cerrar'),
        ),
      ],
    );
  }
}
