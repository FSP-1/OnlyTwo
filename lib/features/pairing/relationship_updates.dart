import 'dart:async';

import 'package:flutter/widgets.dart';

import 'pairing_repository.dart';

mixin RelationshipUpdates<T extends StatefulWidget> on State<T> {
  StreamSubscription<RelationshipChange>? _relationshipUpdates;

  void watchRelationship(
    PairingRepository? repository,
    Future<void> Function() refresh,
  ) {
    _relationshipUpdates = repository?.changes.listen((_) async {
      if (!mounted) return;
      try {
        await refresh();
      } catch (_) {
        // The view handles a failed refresh through its normal loading state.
      }
    });
  }

  @override
  void dispose() {
    unawaited(_relationshipUpdates?.cancel());
    super.dispose();
  }
}
