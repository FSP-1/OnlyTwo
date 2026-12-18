enum SharedItemKind {
  calendar('Cita'),
  goal('Meta'),
  photo('Foto'),
  journal('Entrada');

  const SharedItemKind(this.label);
  final String label;
}

typedef SharedItemRef = ({SharedItemKind kind, String id});
typedef SharedItem = ({SharedItemRef ref, String title});
typedef DatedSharedItem = ({SharedItemRef ref, String title, DateTime? date});

class SharedItemLink {
  factory SharedItemLink(SharedItemRef left, SharedItemRef right) =>
      _key(left).compareTo(_key(right)) <= 0
      ? SharedItemLink._(left, right)
      : SharedItemLink._(right, left);

  const SharedItemLink._(this.first, this.second);

  final SharedItemRef first;
  final SharedItemRef second;

  static String _key(SharedItemRef ref) => '${ref.kind.name}:${ref.id}';

  String get scope => 'link:${_key(first)}:${_key(second)}';

  SharedItemRef? other(SharedItemRef ref) => ref == first
      ? second
      : ref == second
      ? first
      : null;
}
