import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../home/couple_dashboard_data.dart';
import '../integration/shared_item_link.dart';
import '../../core/communication/encrypted_transport_frame.dart';
import '../album/album_organization.dart';
import '../album/album_photo.dart';
import '../calendar/shared_calendar_event.dart';
import '../goals/shared_goal.dart';
import '../journal/journal_entry.dart';
import '../chat/chat_message.dart';
import '../chat/sync_checkpoint.dart';
import '../chat/sync_control.dart';
import '../couple/couple_activity.dart';
import '../couple/shared_partner_profile.dart';
import '../identity/local_identity_repository.dart';
import '../statistics/relationship_statistics.dart';
import '../timeline/relationship_milestone.dart';
import 'pairing_protocol.dart';

export '../../core/communication/encrypted_transport_frame.dart'
    show
        TransportException,
        maxSmsPlaintextBytes,
        maxBluetoothPlaintextBytes,
        maxWifiDirectPlaintextBytes;
export 'pairing_protocol.dart' show PairingException, maxPairingCodeLength;

typedef RelationshipChange = ({bool active, bool wakeSync});

enum PairingStage {
  idle,
  waitingForResponse,
  verify,
  awaitingConfirmation,
  active,
}

class PairingView {
  const PairingView(
    this.stage, {
    this.outgoing,
    this.verificationCode,
    this.peerId,
    this.response,
    this.archives = const [],
  });

  final PairingStage stage;
  final String? outgoing;
  final String? verificationCode;
  final String? peerId;
  final String? response;
  final List<ArchivedRelationship> archives;
}

typedef CoupleSummary = ({
  PairingStage stage,
  DateTime? linkedAt,
  int pendingMessages,
  int archivedRelationships,
  CoupleActivity activity,
  LocalProfile localProfile,
  CoupleDashboardData? dashboard,
});

class PairingRepository {
  PairingRepository({
    required this._identity,
    this._storageKey = 'onlytwo.pairing',
    this._clock = DateTime.now,
  });

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  static const _lifetime = Duration(minutes: 15);
  static const _clockTolerance = Duration(minutes: 1);

  final LocalIdentityRepository _identity;
  final String _storageKey;
  final DateTime Function() _clock;
  Future<void> _tail = Future.value();

  int get _now => _clock().millisecondsSinceEpoch;

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<PairingView> load() => _serial(() async => _view(await _current()));

  Future<CoupleSummary> loadCoupleSummary({bool includeDashboard = false}) =>
      _serial(() async {
        final state = await _current();
        final session = state.session;
        final stage = switch (session) {
          null => PairingStage.idle,
          _Session(active: true) => PairingStage.active,
          _Session(response: null) => PairingStage.waitingForResponse,
          _Session(proof: null) => PairingStage.verify,
          _ => PairingStage.awaitingConfirmation,
        };
        return (
          stage: stage,
          linkedAt: session?.linkedAt,
          pendingMessages: state.messages
              .where((message) => !message.incoming && message.needsSync)
              .length,
          archivedRelationships: state.archives.length,
          activity: state.activity,
          localProfile: await _identity.load(),
          dashboard: includeDashboard && session?.active == true
              ? _dashboard(state.activity, session!.role == PairingRole.inviter)
              : null,
        );
      });

  Future<PairingView> begin() => _serial(() async {
    final state = await _current();
    if (state.session != null) {
      throw const PairingException('Ya hay una vinculación en curso o activa.');
    }
    final seed = _newSeed();
    final invite = await _makeOffer(
      role: PairingRole.inviter,
      sessionId: const Uuid().v4(),
      expiresAt: _now + _lifetime.inMilliseconds,
      seed: seed,
    );
    return _save(
      state.withSession(
        _Session(invite: invite, role: PairingRole.inviter, seed: seed),
      ),
    );
  });

  Future<PairingView> receive(String input) => _serial(() async {
    final packet = PairingPacket.parse(input);
    final state = await _current();
    final current = state.session;
    if (packet.kind == 'revoke') return _receiveRevocation(state, packet);
    if (current?.active ?? false) {
      throw const PairingException('Esta instalación ya está vinculada.');
    }
    final updated = switch (packet.kind) {
      'invite' when current == null => await _acceptInvite(state, packet),
      'response'
          when current != null &&
              current.role == PairingRole.inviter &&
              current.response == null =>
        await _acceptResponse(current, packet),
      'confirm' when current != null && current.proof != null =>
        await _activate(current, packet),
      _ => throw const PairingException(
        'El código no corresponde al paso actual.',
      ),
    };
    return _save(state.withSession(updated));
  });

  Future<PairingView> approve() => _serial(() async {
    final state = await _current();
    final current = state.session;
    if (current == null ||
        current.active ||
        current.response == null ||
        current.proof != null) {
      throw const PairingException(
        'La vinculación no está lista para aprobarse.',
      );
    }
    final secrets = await current.secrets();
    final proof = await secrets.approve(
      current.invite.sessionId,
      current.role,
      _identity,
    );
    return _save(state.withSession(current.withProof(proof)));
  });

  Future<String> sealSms(String text) => _seal(text, EncryptedTransport.sms);
  Future<String> sealBluetooth(String text) =>
      _seal(text, EncryptedTransport.bluetooth);

  Future<String> sealWifiDirect(String text) =>
      _seal(text, EncryptedTransport.wifiDirect);

  Future<String> _seal(String text, EncryptedTransport transport) =>
      _serial(() async {
        final prepared = await _prepareFrame(
          await _current(),
          transport,
          utf8.encode(text),
        );
        await _write(prepared.state, notify: false);
        return prepared.frame;
      });

  Future<String?> openSms(String wire) => _open(wire, EncryptedTransport.sms);
  Future<String?> openBluetooth(String wire) =>
      _open(wire, EncryptedTransport.bluetooth);
  Future<String?> openWifiDirect(String wire) =>
      _open(wire, EncryptedTransport.wifiDirect);

  Future<String?> _open(String wire, EncryptedTransport transport) =>
      _serial(() async {
        final received = await _readFrame(wire, transport);
        if (received == null) return null;
        final String text;
        try {
          text = utf8.decode(received.bytes);
        } on FormatException {
          return null;
        }
        await _write(received.state);
        return text;
      });

  Future<List<ChatMessage>> loadChat() =>
      _serial(() async => (await _current()).messages);

  Future<({String id, String frame})> prepareChatMessage(
    ChatTransport transport,
    String text,
  ) => _serial(() async {
    final payload = ChatPayload(const Uuid().v4(), text);
    final prepared = await _prepareFrame(
      await _current(),
      transport.encryption,
      payload.encode(transport),
    );
    final updated = prepared.state;
    await _write(
      updated.withMessages([
        ...updated.messages,
        ChatMessage(
          id: payload.id,
          text: payload.text,
          localTime: _clock().toLocal(),
          state: ChatMessageState.unconfirmed,
        ),
      ]),
      wakeSync: true,
    );
    return (id: payload.id, frame: prepared.frame);
  });

  Future<void> enqueueChatMessage(String text) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) {
      throw const TransportException(
        'Vincula los móviles antes de guardar el mensaje.',
      );
    }
    final payload = ChatPayload(const Uuid().v4(), text);
    payload.encode(ChatTransport.wifiDirect);
    await _write(
      state.withMessages([
        ...state.messages,
        ChatMessage(
          id: payload.id,
          text: text,
          localTime: _clock().toLocal(),
          state: ChatMessageState.unconfirmed,
        ),
      ]),
      wakeSync: true,
    );
  });

  Future<void> confirmChatSubmission(String id) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) return;
    final index = state.messages.indexWhere(
      (message) =>
          message.id == id && message.state == ChatMessageState.unconfirmed,
    );
    if (index < 0) return;
    final messages = state.messages.toList();
    messages[index] = messages[index].update(ChatMessageState.submitted);
    await _write(state.withMessages(messages));
  });

  Future<String?> prepareChatRetry(
    ChatTransport transport,
    String id,
  ) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) return null;
    final message = state.messages.where((entry) => entry.id == id).firstOrNull;
    if (message == null || !message.needsSync) return null;
    final payload = ChatPayload(id, message.incoming ? '' : message.text);
    if (!message.incoming &&
        utf8.encode(message.text).length > transport.maxTextBytes) {
      return null;
    }
    final bytes = message.incoming
        ? payload.encodeReceipt()
        : payload.encode(transport);
    final prepared = await _prepareFrame(state, transport.encryption, bytes);
    await _write(prepared.state, notify: false);
    return prepared.frame;
  });

  Future<void> confirmChatReceiptSubmission(String id) => _serial(() async {
    final state = await _current();
    final index = state.messages.indexWhere(
      (message) =>
          message.id == id && message.incoming && message.receiptPending,
    );
    if (state.session?.active != true || index < 0) return;
    final messages = state.messages.toList();
    messages[index] = messages[index].update(ChatMessageState.received);
    await _write(state.withMessages(messages));
  });

  Future<CoupleActivity> loadCoupleActivity() =>
      _serial(() async => (await _current()).activity);

  Future<({List<DatedSharedItem> linked, List<DatedSharedItem> available})>
  loadItemLinks(SharedItemRef origin) => _serial(() async {
    final state = await _current();
    final items = _sharedItems(state);
    if (!items.any((item) => item.ref == origin)) {
      return (linked: <DatedSharedItem>[], available: <DatedSharedItem>[]);
    }
    final linked = <DatedSharedItem>[];
    final available = <DatedSharedItem>[];
    for (final item in items) {
      if (item.ref.kind == origin.kind) continue;
      final scope = SharedItemLink(origin, item.ref).scope;
      final event = _linkEvent(state, scope);
      (event?.value == 1 ? linked : available).add(item);
    }
    return (linked: linked, available: available);
  });

  Future<void> setItemLink(
    SharedItemRef origin,
    SharedItemRef destination, {
    required bool linked,
  }) => _serial(() async {
    final state = await _current();
    final items = _sharedItems(state).map((item) => item.ref).toSet();
    if (origin.kind == destination.kind ||
        !items.contains(origin) ||
        !items.contains(destination)) {
      throw const TransportException(
        'Uno de los elementos ya no está disponible.',
      );
    }
    final link = SharedItemLink(origin, destination);
    final previous = _linkEvent(state, link.scope);
    if ((previous?.value == 1) == linked) return;
    final revision = (previous?.revision ?? 0) + 1;
    if (revision > 0xffffffff) {
      throw const TransportException(
        'Este vínculo agotó su contador de cambios.',
      );
    }
    final event = CoupleEvent(
      id: const Uuid().v4(),
      revision: revision,
      value: linked ? 1 : 0,
      link: link,
    );
    await _write(
      state.withActivity(
        state.activity.set(event, incoming: false, pending: true),
      ),
      wakeSync: true,
    );
  });

  CoupleEvent? _linkEvent(_Lifecycle state, String scope) {
    final own = state.activity.own[scope]?.event;
    final peer = state.activity.peer[scope]?.event;
    if (own == null) return peer;
    if (peer == null) return own;
    if (own.revision == peer.revision) {
      return state.session?.role == PairingRole.inviter ? own : peer;
    }
    return own.revision > peer.revision ? own : peer;
  }

  List<DatedSharedItem> _sharedItems(_Lifecycle state) {
    if (state.session?.active != true) return const [];
    final activity = state.activity;
    final ownWinsTie = state.session?.role == PairingRole.inviter;
    return [
      for (final event in activity.calendarEvents(ownWinsTie: ownWinsTie))
        (
          ref: (kind: SharedItemKind.calendar, id: event.id),
          title: event.details.title,
          date: event.details.day,
        ),
      for (final goal in activity.goals(ownWinsTie: ownWinsTie))
        (
          ref: (kind: SharedItemKind.goal, id: goal.id),
          title: goal.details.title,
          date: goal.details.planning.due,
        ),
      for (final photo in activity.albumPhotos())
        (
          ref: (kind: SharedItemKind.photo, id: photo.id),
          title: photo.caption,
          date: photo.createdAt,
        ),
      for (final entry in activity.journalEntries())
        (
          ref: (kind: SharedItemKind.journal, id: entry.id),
          title: entry.note.details.title.isEmpty
              ? entry.note.text
              : entry.note.details.title,
          date: entry.note.entryDate,
        ),
    ];
  }

  Future<SharedAlbum> loadAlbum() => _serial(() async {
    final state = await _current();
    final pending = {
      for (final entry in state.activity.own.values)
        if (entry.pending && entry.event.isSharedAlbum) entry.event.target,
    };
    final photos = state.activity.albumPhotos();
    return (
      active: state.session?.active == true,
      photos: photos,
      organization: state.visibleAlbumOrganization(photos),
      pending: pending.length,
    );
  });

  Future<void> saveAlbumCollection(
    String name,
    Set<String> photoIds, {
    String? id,
  }) => _changeSharedAlbum((state) {
    final title = name.trim();
    if (title.isEmpty || title.runes.length > maxAlbumNameLength) {
      throw const TransportException(
        'Escribe un nombre de hasta 60 caracteres.',
      );
    }
    final target = id ?? const Uuid().v4();
    final previous = _collectionHeader(state, target);
    if (id != null && previous?.albumChange?.name == null) {
      throw const TransportException('El álbum ya no está disponible.');
    }
    final activity = _writeCollectionHeader(
      state.activity,
      target,
      previous,
      AlbumCollectionChange.rename(title),
    );
    return _addCollectionMembers(
      activity,
      target,
      _availableAlbumPhotos(state, photoIds),
    );
  });

  Future<void> addPhotosToAlbumCollection(String id, Set<String> photoIds) =>
      _changeSharedAlbum((state) {
        if (_collectionHeader(state, id)?.albumChange?.name == null) {
          throw const TransportException('El álbum ya no está disponible.');
        }
        return _addCollectionMembers(
          state.activity,
          id,
          _availableAlbumPhotos(state, photoIds),
        );
      });

  Future<void> removeAlbumCollection(String id) => _changeSharedAlbum((state) {
    final previous = _collectionHeader(state, id);
    if (previous?.albumChange?.name == null) return state.activity;
    return _writeCollectionHeader(
      state.activity,
      id,
      previous,
      const AlbumCollectionChange.remove(),
    );
  });

  Future<void> _changeSharedAlbum(CoupleActivity Function(_Lifecycle) change) =>
      _serial(() async {
        final state = await _current();
        if (state.session?.active != true) {
          throw const TransportException(
            'Vincula los móviles para usar el álbum.',
          );
        }
        final activity = change(state);
        if (!identical(activity, state.activity)) {
          await _write(state.withActivity(activity), wakeSync: true);
        }
      });

  CoupleEvent? _collectionHeader(_Lifecycle state, String id) =>
      state.activity.collectionHeader(
        id,
        ownWinsTie: state.session?.role == PairingRole.inviter,
      );

  Set<String> _availableAlbumPhotos(_Lifecycle state, Set<String> ids) => {
    for (final photo in state.activity.albumPhotos())
      if (ids.contains(photo.id)) photo.id,
  };

  CoupleActivity _writeCollectionHeader(
    CoupleActivity activity,
    String id,
    CoupleEvent? previous,
    AlbumCollectionChange change,
  ) {
    if (previous != null && previous.albumChange!.name == change.name) {
      return activity;
    }
    final revision = previous?.revision ?? 0;
    if (revision == 0xffffffff) {
      throw const TransportException(
        'Este álbum agotó su contador de cambios.',
      );
    }
    return activity.set(
      CoupleEvent.collection(
        id: const Uuid().v4(),
        revision: revision + 1,
        target: id,
        change: change,
      ),
      incoming: false,
      pending: true,
    );
  }

  CoupleActivity _addCollectionMembers(
    CoupleActivity activity,
    String id,
    Set<String> photos,
  ) {
    for (final photo in photos) {
      final scope = CoupleEvent.collectionScope(id, photo);
      if (activity.own.containsKey(scope) || activity.peer.containsKey(scope)) {
        continue;
      }
      activity = activity.set(
        CoupleEvent.collection(
          id: const Uuid().v4(),
          revision: 1,
          target: id,
          change: AlbumCollectionChange.add(photo),
        ),
        incoming: false,
        pending: true,
      );
    }
    return activity;
  }

  Future<void> setAlbumFavorite(String id, bool favorite) =>
      _changeAlbumOrganization((state) {
        if (favorite &&
            state.activity.albumPhoto(id, incoming: false) == null &&
            state.activity.albumPhoto(id, incoming: true) == null) {
          throw const TransportException('La foto ya no está disponible.');
        }
        return state.albumOrganization.withFavorite(id, favorite);
      });

  Future<void> _changeAlbumOrganization(
    AlbumOrganization Function(_Lifecycle) change,
  ) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) {
      throw const TransportException('Vincula los móviles para usar el álbum.');
    }
    await _write(state.withAlbumOrganization(change(state)));
  });

  Future<void> addAlbumPhoto(List<int> image, String description) =>
      _addAlbumPhotos([image], description: description);

  Future<void> importAlbumPhotos(
    List<List<int>> images, {
    String? collectionId,
  }) => _addAlbumPhotos(images, collectionId: collectionId);

  Future<void> _addAlbumPhotos(
    List<List<int>> images, {
    String description = '',
    String? collectionId,
  }) => _serial(() async {
    if (images.isEmpty) return;
    final state = await _current();
    if (state.session?.active != true) {
      throw const TransportException('Vincula los móviles para usar el álbum.');
    }
    final caption = description.trim();
    if (utf8.encode(caption).length > maxAlbumCaptionBytes) {
      throw const TransportException('El pie de foto supera los 80 bytes.');
    }
    if (images.any((image) => !AlbumPhoto.supportsImage(image))) {
      throw const TransportException(
        'La foto no tiene el formato o tamaño admitido.',
      );
    }
    if (collectionId != null &&
        _collectionHeader(state, collectionId)?.albumChange?.name == null) {
      throw const TransportException('El álbum ya no está disponible.');
    }

    var activity = state.activity;
    final ids = <String>{};
    final now = _clock().toLocal();
    for (final image in images) {
      final photo = AlbumPhoto(
        id: const Uuid().v4(),
        image: Uint8List.fromList(image),
        caption: caption,
        createdAt: now,
        incoming: false,
      );
      ids.add(photo.id);
      final blob = photo.encode();
      final count = (blob.length + albumPartBytes - 1) ~/ albumPartBytes;
      for (var index = 0; index < count; index++) {
        final start = index * albumPartBytes;
        final event = CoupleEvent.album(
          id: const Uuid().v4(),
          target: photo.id,
          albumPart: AlbumPart(
            index: index,
            total: count,
            bytes: blob.sublist(
              start,
              min(start + albumPartBytes, blob.length),
            ),
          ),
        );
        activity = activity.set(event, incoming: false, pending: true);
      }
    }

    if (collectionId != null) {
      activity = _addCollectionMembers(activity, collectionId, ids);
    }
    await _write(state.withActivity(activity), wakeSync: true);
  });

  Future<void> removeAlbumPhoto(String id) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true ||
        state.activity.albumPhoto(id, incoming: false) == null) {
      throw const TransportException(
        'Solo puedes quitar fotos propias del álbum activo.',
      );
    }
    final event = CoupleEvent.album(id: const Uuid().v4(), target: id);
    await _write(
      state
          .withActivity(state.activity.removeAlbumPhoto(event, incoming: false))
          .withAlbumOrganization(state.albumOrganization.withoutPhoto(id)),
      wakeSync: true,
    );
  });

  Future<({bool active, List<SharedCalendarEvent> events, int pending})>
  loadCalendar() => _serial(() async {
    final state = await _current();
    final session = state.session;
    if (session?.active != true) {
      return (active: false, events: const <SharedCalendarEvent>[], pending: 0);
    }
    return (
      active: true,
      events: state.activity.calendarEvents(
        ownWinsTie: session!.role == PairingRole.inviter,
      ),
      pending: state.activity.own.values
          .where((entry) => entry.pending && entry.event.isCalendar)
          .length,
    );
  });

  Future<void> saveCalendarEvent(
    DateTime day,
    String text, {
    String? id,
  }) async {
    final civilDay = CalendarDetails.civilDay(day);
    final title = text.trim();
    if (civilDay.year < 1 || civilDay.year > 9999) {
      throw const TransportException('La fecha no es válida.');
    }
    if (title.isEmpty || utf8.encode(title).length > maxCalendarTitleBytes) {
      throw const TransportException(
        'Escribe un título de entre 1 y 26 bytes.',
      );
    }
    await _changeCalendar(id, CalendarDetails(day: civilDay, title: title));
  }

  Future<void> saveAnniversary(DateTime day) =>
      saveCalendarEvent(day, 'Aniversario', id: anniversaryEventId);

  Future<void> deleteCalendarEvent(String id) {
    if (id == anniversaryEventId) {
      throw const TransportException('Cambia la fecha desde Aniversario.');
    }
    return _changeCalendar(id, null);
  }

  Future<void> _changeCalendar(
    String? id,
    CalendarDetails? details,
  ) => _serial(() async {
    final state = await _current();
    final session = state.session;
    if (session == null || !session.active) {
      throw const TransportException(
        'Vincula los móviles para usar el calendario.',
      );
    }
    final target = id ?? const Uuid().v4();
    final previous = state.activity.calendarEvent(
      target,
      ownWinsTie: session.role == PairingRole.inviter,
    );
    if (id != null && id != anniversaryEventId && previous?.details == null) {
      throw const TransportException('Esta cita ya no está en el calendario.');
    }
    final current = previous?.details;
    if (current != null &&
        details != null &&
        current.packedDay == details.packedDay &&
        current.title == details.title) {
      return;
    }
    if (previous?.revision == 0xffffffff) {
      throw const TransportException('Esta cita agotó su contador de cambios.');
    }
    final event = CoupleEvent.calendar(
      id: const Uuid().v4(),
      target: target,
      revision: (previous?.revision ?? 0) + 1,
      details: details,
    );
    await _write(
      state.withActivity(
        state.activity.set(event, incoming: false, pending: true),
      ),
      wakeSync: true,
    );
  });

  Future<RelationshipStatistics?> loadRelationshipStatistics() =>
      _serial(() async {
        final state = await _current();
        final session = state.session;
        if (session?.active != true) return null;
        final activity = state.activity;
        final ownWinsTie = session?.role == PairingRole.inviter;
        return _statistics(
          activity,
          ownWinsTie,
          activity.calendarEvents(ownWinsTie: ownWinsTie),
          activity.albumPhotos(),
        );
      });

  CoupleDashboardData _dashboard(CoupleActivity activity, bool ownWinsTie) {
    final events = activity.calendarEvents(ownWinsTie: ownWinsTie);
    final photos = activity.albumPhotos();
    return CoupleDashboardData(
      events: events,
      recentPhotos: photos.take(3).toList(growable: false),
      statistics: _statistics(activity, ownWinsTie, events, photos),
    );
  }

  RelationshipStatistics _statistics(
    CoupleActivity activity,
    bool ownWinsTie,
    List<SharedCalendarEvent> events,
    List<AlbumPhoto> photos,
  ) {
    final goals = activity
        .goals(ownWinsTie: ownWinsTie)
        .where((goal) => !goal.details.planning.wish)
        .toList();
    return RelationshipStatistics.fromDates(
      appointments: events
          .where((event) => !event.isAnniversary)
          .map((event) => event.details.day),
      photos: photos.map((photo) => photo.createdAt.toLocal()),
      journalEntries: activity.journalEntries().map(
        (entry) => entry.note.entryDate,
      ),
      goals: goals.length,
      completedGoals: goals.where((goal) => goal.details.completed).length,
    );
  }

  Future<({bool active, List<RelationshipMilestone> milestones})>
  loadTimeline() => _serial(() async {
    final state = await _current();
    final session = state.session;
    if (session == null || !session.active) {
      return (active: false, milestones: const <RelationshipMilestone>[]);
    }
    final activity = state.activity;
    final ownWinsTie = session.role == PairingRole.inviter;
    final photos = activity.albumPhotos();
    final journal = activity.journalEntries();
    final goals = activity.goals(ownWinsTie: ownWinsTie);
    final dates = _relationshipDates(activity, session);
    final refs = <SharedItemRef>{
      for (final date in dates) ?date.source,
      for (final photo in photos) (kind: SharedItemKind.photo, id: photo.id),
      for (final entry in journal) (kind: SharedItemKind.journal, id: entry.id),
      for (final goal in goals) (kind: SharedItemKind.goal, id: goal.id),
    };
    final counts = <SharedItemRef, int>{};
    final visited = <String>{};
    for (final pending in [...activity.own.values, ...activity.peer.values]) {
      final link = pending.event.link;
      if (link == null ||
          !visited.add(link.scope) ||
          !refs.contains(link.first) ||
          !refs.contains(link.second) ||
          _linkEvent(state, link.scope)?.value != 1) {
        continue;
      }
      counts.update(link.first, (count) => count + 1, ifAbsent: () => 1);
      counts.update(link.second, (count) => count + 1, ifAbsent: () => 1);
    }
    final milestones = _timeline(
      [
        ...dates,
        for (final goal in goals)
          if (goal.details.planning.due case final day?)
            RelationshipMilestone(
              MilestoneKind.goal,
              day,
              title: goal.details.title,
              source: (kind: SharedItemKind.goal, id: goal.id),
            ),
      ],
      photos,
      journal,
    );
    return (
      active: true,
      milestones: [
        for (final item in milestones)
          RelationshipMilestone(
            item.kind,
            item.day,
            title: item.title,
            source: item.source,
            relatedCount: counts[item.source] ?? 0,
          ),
      ],
    );
  });

  static List<RelationshipMilestone> _relationshipDates(
    CoupleActivity activity,
    _Session session,
  ) => [
    if (session.linkedAt case final linked?)
      RelationshipMilestone(MilestoneKind.linked, linked.toLocal()),
    for (final event in activity.calendarEvents(
      ownWinsTie: session.role == PairingRole.inviter,
    ))
      RelationshipMilestone(
        event.isAnniversary
            ? MilestoneKind.anniversary
            : MilestoneKind.calendar,
        event.details.day,
        title: event.isAnniversary ? null : event.details.title,
        source: (kind: SharedItemKind.calendar, id: event.id),
      ),
  ];

  Future<({bool active, List<SharedGoal> goals, int pending})> loadGoals() =>
      _serial(() async {
        final state = await _current();
        final session = state.session;
        return (
          active: session?.active == true,
          goals: state.activity.goals(
            ownWinsTie: session?.role == PairingRole.inviter,
          ),
          pending: state.activity.own.values
              .where((entry) => entry.pending && entry.event.isGoal)
              .length,
        );
      });

  Future<void> saveGoal(String title, {String? id, GoalPlanning? planning}) =>
      _changeGoal(id, title: title, planning: planning);
  Future<void> setGoalCompleted(String id, bool completed) =>
      _changeGoal(id, completed: completed);
  Future<void> removeGoal(String id) => _changeGoal(id);

  Future<void> _changeGoal(
    String? id, {
    String? title,
    bool? completed,
    GoalPlanning? planning,
  }) => _serial(() async {
    final state = await _current();
    final session = state.session;
    if (session == null || !session.active) {
      throw const TransportException(
        'Vincula los móviles para usar la lista de metas.',
      );
    }
    final target = id ?? const Uuid().v4();
    final previous = state.activity.goalEvent(
      target,
      ownWinsTie: session.role == PairingRole.inviter,
    );
    final current = previous?.goalDetails;
    if (id != null && current == null) {
      throw const TransportException('Esta meta ya no está en la lista.');
    }
    final revision = previous?.revision ?? 0;
    if (revision == 0xffffffff) {
      throw const TransportException('Esta meta agotó su contador de cambios.');
    }
    GoalDetails? details;
    if (title != null || completed != null) {
      final options = planning ?? current?.planning ?? defaultGoalPlanning;
      final due = options.due;
      if (due != null && (due.year < 1 || due.year > 9999)) {
        throw const TransportException('La fecha no es válida.');
      }
      details = GoalDetails.decode(
        utf8.encode(title ?? current!.title),
        completed: completed ?? current?.completed ?? false,
        planning: options,
      );
      if (details == null) {
        throw const TransportException('Escribe un título de hasta 120 bytes.');
      }
      if (details.title == current?.title &&
          details.completed == current?.completed &&
          details.planning == current?.planning) {
        return;
      }
    }
    final event = CoupleEvent.goal(
      id: const Uuid().v4(),
      target: target,
      revision: revision + 1,
      goalDetails: details,
    );
    await _write(
      state.withActivity(
        state.activity.set(event, incoming: false, pending: true),
      ),
      wakeSync: true,
    );
  });

  Future<({bool active, List<JournalEntry> entries, int pending})>
  loadJournal() => _serial(() async {
    final state = await _current();
    return (
      active: state.session?.active == true,
      entries: state.journalEntries,
      pending: state.activity.own.values
          .where((entry) => entry.pending && entry.event.isJournal)
          .length,
    );
  });

  Future<void> savePrivateJournalEntry(
    String text, {
    String? id,
    JournalDetails details = defaultJournalDetails,
  }) => _changePrivateJournal(id, text: text, details: details);

  Future<void> removePrivateJournalEntry(String id) =>
      _changePrivateJournal(id);

  Future<void> _changePrivateJournal(
    String? id, {
    String? text,
    JournalDetails details = defaultJournalDetails,
  }) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) {
      throw const TransportException(
        'Vincula los móviles para usar el diario.',
      );
    }
    final previous = state.privateJournal
        .where((entry) => entry.id == id)
        .firstOrNull;
    if (id != null && previous == null) {
      throw const TransportException(
        'Solo puedes cambiar tus propias entradas.',
      );
    }
    JournalEntry? updated;
    if (text != null) {
      final note = JournalNote.decode(
        previous?.note.createdSeconds ?? _now ~/ 1000,
        utf8.encode(text.trim()),
        details: details,
      );
      if (note == null) {
        throw const TransportException(
          'Revisa el título y el tamaño de la entrada.',
        );
      }
      updated = JournalEntry(
        id ?? const Uuid().v4(),
        note,
        incoming: false,
        localOnly: true,
      );
    }
    await _write(
      state.withPrivateJournal([
        for (final entry in state.privateJournal)
          if (entry.id != id) entry,
        ?updated,
      ]),
    );
  });

  Future<void> saveJournalEntry(
    String text, {
    String? id,
    JournalDetails? details,
  }) => _changeJournal(id, text, details: details);

  Future<void> removeJournalEntry(String id) => _changeJournal(id, null);

  Future<void> _changeJournal(
    String? id,
    String? text, {
    JournalDetails? details,
  }) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) {
      throw const TransportException(
        'Vincula los móviles para usar el diario.',
      );
    }
    final target = id ?? const Uuid().v4();
    final previous =
        state.activity.own[CoupleEvent.journalScope(target)]?.event;
    if (id != null && previous?.journalNote == null) {
      throw const TransportException(
        'Solo puedes cambiar tus propias entradas.',
      );
    }
    if (previous?.revision == 0xffffffff) {
      throw const TransportException(
        'Esta entrada agotó su contador de cambios.',
      );
    }
    JournalNote? note;
    if (text != null) {
      final current = previous?.journalNote;
      final fields = details ?? current?.details ?? defaultJournalDetails;
      final photo = fields.photoId;
      if (photo != null &&
          photo != current?.details.photoId &&
          state.activity.albumPhoto(photo, incoming: false) == null &&
          state.activity.albumPhoto(photo, incoming: true) == null) {
        throw const TransportException('La foto ya no está disponible.');
      }
      note = JournalNote.decode(
        previous?.journalNote?.createdSeconds ?? _now ~/ 1000,
        utf8.encode(text.trim()),
        details: fields,
      );
      if (note == null) {
        throw TransportException(
          fields == defaultJournalDetails
              ? 'Escribe una entrada de hasta 440 bytes.'
              : 'Revisa el título y el tamaño de la entrada.',
        );
      }
      if (note.text == current?.text && note.details == current?.details) {
        return;
      }
    }
    final event = CoupleEvent.journal(
      id: const Uuid().v4(),
      target: target,
      revision: (previous?.revision ?? 0) + 1,
      journalNote: note,
    );
    await _write(
      state.withActivity(
        state.activity.set(event, incoming: false, pending: true),
      ),
      wakeSync: true,
    );
  });

  Future<void> publishLocalProfile() => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) return;
    final local = await _identity.load();
    final previous = state.activity.sharedProfile(incoming: false);
    if (previous == null && local.displayName.isEmpty && local.photo == null) {
      return;
    }
    final payload = SharedPartnerProfile(
      local.displayName,
      local.photo,
    ).encode();
    if (previous != null &&
        base64Encode(previous.profile.encode()) == base64Encode(payload)) {
      return;
    }
    final revision = (previous?.revision ?? 0) + 1;
    if (revision > 0xffffffff) {
      throw const TransportException('El perfil agotó su contador de cambios.');
    }
    final target = const Uuid().v4();
    final total = (payload.length + albumPartBytes - 1) ~/ albumPartBytes;
    final parts = [
      for (var index = 0; index < total; index++)
        PendingCoupleEvent(
          CoupleEvent.album(
            id: const Uuid().v4(),
            target: target,
            revision: revision,
            isProfile: true,
            albumPart: AlbumPart(
              index: index,
              total: total,
              bytes: payload.sublist(
                index * albumPartBytes,
                min((index + 1) * albumPartBytes, payload.length),
              ),
            ),
          ),
          pending: true,
        ),
    ];
    await _write(
      state.withActivity(
        state.activity.withProfileParts(parts, incoming: false),
      ),
      wakeSync: true,
    );
  });

  Future<void> setMood(CoupleMood mood, {String note = ''}) => _setCoupleEvent(
    mood.index,
    note: mood == CoupleMood.none ? '' : note.trim(),
  );

  Future<void> sendGesture(CoupleGesture gesture) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) {
      throw const TransportException(
        'Vincula los móviles para compartir un cambio.',
      );
    }
    final event = CoupleEvent(
      id: const Uuid().v4(),
      revision: 1,
      value: gesture.index,
      gestureAt: _now ~/ 1000,
    );
    await _write(
      state.withActivity(
        state.activity.set(event, incoming: false, pending: true),
      ),
      wakeSync: true,
    );
  });

  Future<void> setChatReaction(String id, CoupleReaction reaction) =>
      _setCoupleEvent(reaction.index, target: id);

  Future<void> _setCoupleEvent(
    int value, {
    String? target,
    String note = '',
  }) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) {
      throw const TransportException(
        'Vincula los móviles para compartir un cambio.',
      );
    }
    if (target != null &&
        !state.messages.any(
          (message) => message.id == target && message.incoming,
        )) {
      throw const TransportException(
        'Puedes reaccionar a mensajes recibidos en este vínculo.',
      );
    }
    final previous = state.activity.own[target ?? '']?.event;
    if (utf8.encode(note).length > maxMoodNoteBytes) {
      throw const TransportException('La nota del estado es demasiado larga.');
    }
    if ((previous?.value ?? 0) == value && (previous?.moodNote ?? '') == note) {
      return;
    }
    if (previous?.revision == 0xffffffff) {
      throw const TransportException('Este cambio agotó su contador.');
    }
    final event = CoupleEvent(
      id: const Uuid().v4(),
      revision: (previous?.revision ?? 0) + 1,
      value: value,
      target: target,
      moodNote: note,
    );
    await _write(
      state.withActivity(
        state.activity.set(event, incoming: false, pending: true),
      ),
      wakeSync: true,
    );
  });

  Future<String?> prepareCoupleRetry(
    ChatTransport transport,
    String id, {
    required bool incoming,
  }) => _serial(() async {
    final state = await _current();
    if (state.session?.active != true) return null;
    final entries = incoming ? state.activity.peer : state.activity.own;
    final entry = entries.values
        .where((entry) => entry.event.id == id)
        .firstOrNull;
    if (entry == null || !entry.pending) return null;
    if (transport == ChatTransport.sms && entry.event.requiresNearby) {
      return null;
    }
    final bytes = incoming
        ? ChatPayload(id, '').encodeReceipt()
        : entry.event.encode();
    final prepared = await _prepareFrame(state, transport.encryption, bytes);
    await _write(prepared.state, notify: false);
    return prepared.frame;
  });

  Future<void> confirmCoupleReceiptSubmission(String id) => _serial(() async {
    final state = await _current();
    final entry = state.activity.peer.values
        .where((entry) => entry.event.id == id)
        .firstOrNull;
    if (state.session?.active != true || entry == null || !entry.pending) {
      return;
    }
    await _write(
      state.withActivity(
        state.activity.set(entry.event, incoming: true, pending: false),
      ),
    );
  });

  Future<bool> _acceptAlbumEvent(_Lifecycle updated, CoupleEvent event) async {
    final activity = updated.activity;
    final id = event.target!;
    final previous = activity.peer[event.scope]?.event;
    final part = event.albumPart;
    if (part != null && activity.albumRemoved(id, incoming: true)) return false;
    if (previous != null) {
      if (!previous.sameOperation(event)) {
        return false;
      }
      await _write(
        updated.withActivity(
          activity.set(previous, incoming: true, pending: true),
        ),
        wakeSync: true,
      );
      return false;
    }
    if (part == null) {
      await _write(
        updated
            .withActivity(activity.removeAlbumPhoto(event, incoming: true))
            .withAlbumOrganization(updated.albumOrganization.withoutPhoto(id)),
        wakeSync: true,
      );
      return true;
    }
    final existing = activity.albumParts(id, incoming: true);
    if (existing.isNotEmpty && existing.first.total != part.total) return false;
    final changed = activity.set(event, incoming: true, pending: true);
    final complete = existing.length + 1 == part.total;
    if (complete && changed.albumPhoto(id, incoming: true) == null) {
      return false;
    }
    await _write(updated.withActivity(changed), wakeSync: true);
    return complete;
  }

  Future<bool> _acceptProfilePart(_Lifecycle state, CoupleEvent event) async {
    final activity = state.activity;
    final records = activity.profileParts(incoming: true).toList();
    if (records.any((entry) => entry.event.revision > event.revision)) {
      return false;
    }
    final revision = records
        .where((entry) => entry.event.revision == event.revision)
        .toList();
    final part = event.albumPart!;
    if (revision.any(
      (entry) =>
          entry.event.target != event.target ||
          entry.event.albumPart!.total != part.total,
    )) {
      return false;
    }
    final previous = activity.peer[event.scope]?.event;
    if (previous != null && !previous.sameOperation(event)) {
      return false;
    }
    final next = [
      ...revision.where((entry) => entry.event.scope != event.scope),
      PendingCoupleEvent(event, pending: true),
    ];
    final complete = next.length == part.total;
    if (complete &&
        SharedPartnerProfile.assemble(
              next.map((entry) => entry.event.albumPart!).toList(),
            ) ==
            null) {
      return false;
    }
    final visible = complete ? null : activity.sharedProfile(incoming: true);
    final merged = activity.withProfileParts([
      if (visible != null)
        ...records.where(
          (entry) =>
              entry.event.revision == visible.revision &&
              visible.revision != event.revision,
        ),
      ...next,
    ], incoming: true);
    await _write(state.withActivity(merged), wakeSync: true);
    return complete && previous == null;
  }

  Future<bool> _acceptCoupleEvent(
    _Lifecycle updated,
    List<int> bytes,
    ChatTransport transport,
  ) async {
    final event = CoupleEvent.decode(bytes);
    if (event == null) return false;
    if (transport == ChatTransport.sms && event.requiresNearby) return false;
    if (event.isProfile) return _acceptProfilePart(updated, event);
    if (event.isAlbum) {
      return _acceptAlbumEvent(updated, event);
    }
    final target = event.target;
    if (event.albumChange == null &&
        !event.isCalendar &&
        !event.isJournal &&
        !event.isGoal &&
        target != null &&
        !updated.messages.any(
          (message) => message.id == target && !message.incoming,
        )) {
      return false;
    }
    final previous = updated.activity.peer[event.scope]?.event;
    final previousRevision = previous?.revision ?? 0;
    final wouldRestore =
        previous?.isVersionedRemoval == true && !event.isVersionedRemoval;
    final changed = !wouldRestore && event.revision > previousRevision;
    final duplicate = previous?.sameOperation(event) ?? false;
    final activity = changed
        ? updated.activity.set(event, incoming: true, pending: true)
        : duplicate
        ? updated.activity.set(previous!, incoming: true, pending: true)
        : updated.activity;
    await _write(
      updated.withActivity(activity),
      notify: changed || duplicate,
      wakeSync: changed || duplicate,
    );
    return changed;
  }

  Future<({String sessionId, bool leader, SyncCheckpoint checkpoint})?>
  loadNearbySync() => _serial(() async {
    final state = await _current();
    final session = state.session;
    if (session?.active != true) return null;
    return (
      sessionId: session!.invite.sessionId,
      leader: session.role == PairingRole.inviter,
      checkpoint: state.syncCheckpoint,
    );
  });

  Future<({List<ChatMessage> messages, CoupleActivity activity})>
  loadSyncQueue({String? sessionId}) => _serial(() async {
    final state = await _current();
    _checkNearbySession(state, sessionId);
    return (messages: state.messages, activity: state.activity);
  });

  Future<void> completeNearbyRound(String sessionId, SyncControl control) =>
      _serial(() async {
        final state = await _current();
        _checkNearbySession(state, sessionId);
        if (state.syncCheckpoint.pendingRound != control.roundId) return;
        await _write(
          state.withSyncCheckpoint(
            SyncCheckpoint(lastCompletedRound: control.roundId),
          ),
          notify: false,
        );
      });

  static void _checkNearbySession(_Lifecycle state, String? sessionId) {
    if (sessionId != null &&
        (state.session?.active != true ||
            state.session?.invite.sessionId != sessionId)) {
      throw const TransportException(
        'El vínculo cambió durante la sincronización.',
      );
    }
  }

  Future<String> prepareSyncControl(
    ChatTransport transport,
    SyncControl control, {
    String? sessionId,
  }) => _serial(() async {
    var state = await _current();
    _checkNearbySession(state, sessionId);
    if (sessionId != null &&
        (control.step == SyncStep.offer || control.step == SyncStep.ready)) {
      state = state.withSyncCheckpoint(
        SyncCheckpoint(
          lastCompletedRound: state.syncCheckpoint.lastCompletedRound,
          pendingRound: control.roundId,
        ),
      );
    }
    final prepared = await _prepareFrame(
      state,
      transport.encryption,
      control.encode(),
    );
    await _write(prepared.state, notify: false);
    return prepared.frame;
  });

  Future<bool> acceptChatMessage(ChatTransport transport, String wire) async =>
      (await receiveChatFrame(transport, wire)).changed;

  Future<({bool changed, SyncControl? control, String? sessionId})>
  receiveChatFrame(ChatTransport transport, String wire) => _serial(() async {
    final received = await _readFrame(wire, transport.encryption);
    if (received == null) {
      return (changed: false, control: null, sessionId: null);
    }
    final control = transport == ChatTransport.sms
        ? null
        : SyncControl.decode(received.bytes);
    if (control != null) {
      await _write(received.state, notify: false);
      return (
        changed: false,
        control: control,
        sessionId: received.state.session!.invite.sessionId,
      );
    }
    return (
      changed: await _acceptChatPayload(transport, received),
      control: null,
      sessionId: null,
    );
  });

  Future<bool> _acceptChatPayload(
    ChatTransport transport,
    ({List<int> bytes, _Lifecycle state}) received,
  ) async {
    if (CoupleEvent.matches(received.bytes)) {
      return _acceptCoupleEvent(received.state, received.bytes, transport);
    }
    final payload = ChatPayload.decode(received.bytes);
    if (payload == null) return false;
    final updated = received.state;
    final messages = updated.messages.toList();
    final index = messages.indexWhere((message) => message.id == payload.id);
    if (payload.isReceipt) {
      final activity = updated.activity;
      final entry = activity.own.values
          .where((entry) => entry.event.id == payload.id)
          .firstOrNull;
      if (entry != null) {
        await _write(
          updated.withActivity(
            activity.set(entry.event, incoming: false, pending: false),
          ),
        );
        return entry.pending;
      }
      if (index < 0 || messages[index].incoming) return false;
      final changed = messages[index].state != ChatMessageState.delivered;
      messages[index] = messages[index].update(ChatMessageState.delivered);
      await _write(updated.withMessages(messages));
      return changed;
    }
    if (index >= 0) {
      final original = messages[index];
      if (original.incoming && original.text == payload.text) {
        messages[index] = original.update(
          ChatMessageState.received,
          receiptPending: true,
        );
      }
      await _write(
        updated.withMessages(messages),
        wakeSync: original.incoming && original.text == payload.text,
      );
      return false;
    }
    messages.add(
      ChatMessage(
        id: payload.id,
        text: payload.text,
        localTime: _clock().toLocal(),
        state: ChatMessageState.received,
        receiptPending: true,
      ),
    );
    await _write(updated.withMessages(messages), wakeSync: true);
    return true;
  }

  Future<({String frame, _Lifecycle state})> _prepareFrame(
    _Lifecycle state,
    EncryptedTransport transport,
    List<int> bytes,
  ) async {
    final session = state.session;
    if (session == null || !session.active) {
      throw const TransportException('Vincula los móviles antes de enviar.');
    }
    final counters = state.countersFor(transport).reserve();
    final frame = await EncryptedTransportFrame.seal(
      plaintext: bytes,
      transport: transport,
      relationshipId: session.invite.sessionId,
      senderRole: session.role.name,
      relationshipKey: base64Decode(session.relationshipKey!),
      sequence: counters.sent,
    );
    return (frame: frame, state: state.withCounters(transport, counters));
  }

  Future<({List<int> bytes, _Lifecycle state})?> _readFrame(
    String wire,
    EncryptedTransport transport,
  ) async {
    final frame = EncryptedTransportFrame.parse(wire, transport);
    if (frame == null) return null;
    final state = await _current();
    final session = state.session;
    if (session == null || !session.active) return null;
    final accepted = state.countersFor(transport).accepting(frame.sequence);
    if (accepted == null) return null;

    final bytes = await frame.open(
      relationshipId: session.invite.sessionId,
      senderRole: session.role.peer.name,
      relationshipKey: base64Decode(session.relationshipKey!),
    );
    if (bytes == null) return null;
    return (bytes: bytes, state: state.withCounters(transport, accepted));
  }

  static const _historyFormat = 'onlytwo-history-v1';

  Future<List<ArchivedRelationship>> loadHistorySnapshots() =>
      _serial(() async => _historySnapshots(await _current()));

  List<ArchivedRelationship> _historySnapshots(_Lifecycle state) => [
    if (state.session case final session? when session.active)
      _historyEntry(state, session, capturedWhileActive: true),
    ...state.archives,
  ];

  Future<String> exportHistory() => _serial(
    () async => jsonEncode({
      'format': _historyFormat,
      'relationships': [
        for (final snapshot in _historySnapshots(await _current()))
          snapshot._toJson(portable: true),
      ],
    }),
  );

  Future<int> restoreHistory(String contents) => _serial(() async {
    final document = jsonDecode(contents);
    if (document case {
      'format': _historyFormat,
      'relationships': List<Object?> items,
    }) {
      final state = await _current();
      final known = {
        for (final archive in state.archives) archive.relationshipId,
        if (state.session case final session?) session.invite.sessionId,
      };
      final additions = <ArchivedRelationship>[];
      for (final item in items) {
        if (item is! Map<String, Object?>) {
          throw const FormatException(
            'Hay una relación no válida en la copia.',
          );
        }
        final archive = ArchivedRelationship._decode({
          ...item,
          'noticeContext': null,
          'imported': true,
        });
        if (!Uuid.isValidUUID(fromString: archive.relationshipId) ||
            !Uuid.isValidUUID(fromString: archive.peerId) ||
            archive._endedAt < 0 ||
            archive._endedAt > 253402300799999) {
          throw const FormatException(
            'Hay una relación no válida en la copia.',
          );
        }
        if (known.add(archive.relationshipId)) additions.add(archive);
      }
      if (additions.isNotEmpty) {
        final archives = [...state.archives, ...additions]
          ..sort((a, b) => b._endedAt.compareTo(a._endedAt));
        await _write(state.withArchives(List.unmodifiable(archives)));
      }
      return additions.length;
    }
    throw const FormatException('Los datos de la copia no son compatibles.');
  });

  Future<PairingView> unlink() => _serial(() async {
    final state = await _current();
    final current = state.session;
    if (current == null || !current.active) {
      throw const PairingException('No hay un vínculo activo.');
    }
    return _archive(state, current, local: true);
  });

  Future<String> revocationNotice(String relationshipId) => _serial(() async {
    final state = await _current();
    for (final archive in state.archives) {
      if (archive.relationshipId == relationshipId && archive.endedLocally) {
        final notice = await PairingPacket.sign([
          'revoke',
          archive.relationshipId,
          archive.peerId,
          archive._noticeContext!,
        ], _identity);
        return notice.token;
      }
    }
    throw const PairingException('No hay un aviso local para esta relación.');
  });

  Future<PairingView> _receiveRevocation(
    _Lifecycle state,
    PairingPacket packet,
  ) async {
    final current = state.session;
    if (packet.body
        case [_, 'revoke', String id, String recipient, String context]
        when current != null &&
            current.proof != null &&
            id == current.invite.sessionId &&
            recipient == current.self.installationId) {
      final expected = await current.response!.packet.digest();
      if (context == expected &&
          await packet.verifies(current.peer!.signingKey)) {
        return _archive(state, current, local: false);
      }
    }
    throw const PairingException('El aviso no corresponde a esta relación.');
  }

  Future<PairingView> _archive(
    _Lifecycle state,
    _Session current, {
    required bool local,
  }) async {
    final archive = _historyEntry(
      state,
      current,
      noticeContext: local ? await current.response!.packet.digest() : null,
    );
    final updated = _Lifecycle(
      archives: List.unmodifiable([archive, ...state.archives]),
    );
    await _write(updated);
    return _view(updated);
  }

  ArchivedRelationship _historyEntry(
    _Lifecycle state,
    _Session current, {
    String? noticeContext,
    bool capturedWhileActive = false,
  }) => ArchivedRelationship._(
    relationshipId: current.invite.sessionId,
    peerId: current.peer!.installationId,
    messages: state.messages,
    reactions: Map.unmodifiable({
      for (final message in state.messages)
        if (state.activity.reactionFor(message.id, incoming: message.incoming)
            case final reaction when reaction != CoupleReaction.none)
          message.id: reaction,
    }),
    photos: state.activity.albumPhotos(),
    albumOrganization: state.visibleAlbumOrganization(
      state.activity.albumPhotos(),
    ),
    journal: state.journalEntries,
    goals: state.activity.goals(
      ownWinsTie: current.role == PairingRole.inviter,
    ),
    endedAt: _now,
    relationshipDates: _relationshipDates(state.activity, current),
    noticeContext: noticeContext,
    capturedWhileActive: capturedWhileActive,
  );

  Future<_Session> _acceptInvite(_Lifecycle state, PairingPacket packet) async {
    final invite = PairingOffer(packet, PairingRole.inviter);
    if (state.archives.any(
      (archive) => archive.relationshipId == invite.sessionId,
    )) {
      throw const PairingException('Esta relación ya está archivada.');
    }
    _checkExpiry(invite);
    final self = await _identity.load();
    if (invite.installationId == self.installationId ||
        base64Encode(invite.signingKey) == self.signingPublicKey) {
      throw const PairingException(
        'La invitación pertenece a esta instalación.',
      );
    }
    await invite.verify();
    final seed = _newSeed();
    final response = await _makeOffer(
      role: PairingRole.responder,
      sessionId: invite.sessionId,
      expiresAt: invite.expiresAt,
      seed: seed,
      inviteHash: await invite.packet.digest(),
    );
    return _Session(
      invite: invite,
      response: response,
      role: PairingRole.responder,
      seed: seed,
    );
  }

  Future<_Session> _acceptResponse(
    _Session current,
    PairingPacket packet,
  ) async {
    final response = PairingOffer(packet, PairingRole.responder);
    final invite = current.invite;
    if (response.sessionId != invite.sessionId ||
        response.expiresAt != invite.expiresAt ||
        response.installationId == invite.installationId ||
        base64Encode(response.signingKey) == base64Encode(invite.signingKey) ||
        response.invitationHash != await invite.packet.digest()) {
      throw const PairingException(
        'La respuesta no corresponde a esta invitación.',
      );
    }
    await response.verify();
    return _Session(
      invite: invite,
      response: response,
      role: current.role,
      seed: current.seed,
    );
  }

  Future<_Session> _activate(
    _Session current,
    PairingPacket confirmation,
  ) async {
    final secrets = await current.secrets();
    await secrets.verifyConfirmation(
      confirmation,
      current.peer!,
      current.role.peer,
    );
    return _Session(
      invite: current.invite,
      response: current.response,
      role: current.role,
      proof: current.proof,
      relationshipKey: await secrets.relationshipKey(),
      linkedAt: _clock().toLocal(),
    );
  }

  Future<PairingOffer> _makeOffer({
    required PairingRole role,
    required String sessionId,
    required int expiresAt,
    required List<int> seed,
    String inviteHash = '',
  }) async {
    final profile = await _identity.load();
    final ephemeral = await X25519().newKeyPairFromSeed(seed);
    final packet = await PairingPacket.sign([
      role == PairingRole.inviter ? 'invite' : 'response',
      sessionId,
      profile.installationId,
      profile.signingPublicKey,
      profile.agreementPublicKey,
      base64Encode((await ephemeral.extractPublicKey()).bytes),
      expiresAt,
      inviteHash,
    ], _identity);
    return PairingOffer(packet, role);
  }

  List<int> _newSeed() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(256));
  }

  void _checkExpiry(PairingOffer invite) {
    final remaining = invite.expiresAt - _now;
    if (remaining <= 0 ||
        remaining > (_lifetime + _clockTolerance).inMilliseconds) {
      throw const PairingException(
        'La invitación ha caducado o los relojes no coinciden.',
      );
    }
  }

  Future<_Lifecycle> _current() async {
    final stored = await _storage.read(key: _storageKey);
    if (stored == null) return const _Lifecycle();
    final state = _Lifecycle.decode(stored);
    final session = state.session;
    if (session != null &&
        !session.active &&
        session.invite.expiresAt <= _now) {
      final expired = state.withSession(null);
      await _write(expired);
      return expired;
    }
    final legacy = state.albumOrganization;
    if (session?.active == true && legacy.collections.isNotEmpty) {
      var activity = state.activity;
      for (final item in legacy.collections) {
        activity = _writeCollectionHeader(
          activity,
          item.id,
          _collectionHeader(state, item.id),
          AlbumCollectionChange.rename(item.name),
        );
        activity = _addCollectionMembers(activity, item.id, item.photoIds);
      }
      final migrated = state
          .withActivity(activity)
          .withAlbumOrganization(
            AlbumOrganization(favorites: legacy.favorites),
          );
      await _write(migrated, wakeSync: true);
      return migrated;
    }
    return state;
  }

  final _changes = StreamController<RelationshipChange>.broadcast();
  Stream<RelationshipChange> get changes => _changes.stream;

  Future<void> _write(
    _Lifecycle state, {
    bool notify = true,
    bool wakeSync = false,
  }) async {
    await _storage.write(key: _storageKey, value: state.encode());
    if (notify) {
      _changes.add((active: state.session?.active == true, wakeSync: wakeSync));
    }
  }

  Future<PairingView> _save(_Lifecycle state) async {
    final view = await _view(state);
    _checkExpiry(state.session!.invite);
    await _write(state);
    return view;
  }

  Future<PairingView> _view(_Lifecycle state) async {
    final session = state.session;
    final archives = state.archives;
    if (session == null) {
      return PairingView(PairingStage.idle, archives: archives);
    }

    final peerId = session.peer?.installationId;
    if (session.active) {
      return PairingView(
        PairingStage.active,
        archives: archives,
        outgoing: session.proof!.token,
        peerId: peerId,
      );
    }
    final responseToSend = session.role == PairingRole.responder
        ? session.response!.packet.token
        : null;
    if (session.response == null) {
      return PairingView(
        PairingStage.waitingForResponse,
        archives: archives,
        outgoing: session.invite.packet.token,
      );
    }
    final verification = await (await session.secrets()).verificationCode();
    if (session.proof != null) {
      return PairingView(
        PairingStage.awaitingConfirmation,
        archives: archives,
        outgoing: session.proof!.token,
        verificationCode: verification,
        peerId: peerId,
        response: responseToSend,
      );
    }
    return PairingView(
      PairingStage.verify,
      archives: archives,
      outgoing: responseToSend,
      verificationCode: verification,
      peerId: peerId,
    );
  }
}

class _Session {
  const _Session({
    required this.invite,
    required this.role,
    this.response,
    this.seed,
    this.proof,
    this.relationshipKey,
    this.linkedAt,
  });

  factory _Session.decode(Object? data) {
    if (data
        case {
          'version': 1,
          'role': String role,
          'invite': String invite,
          'response': String? response,
          'ephemeralSeed': String? seed,
          'proof': String? proof,
          'relationshipKey': String? key,
        }
        when (key == null && seed != null ||
                key != null && seed == null && proof != null) &&
            (response != null || (role == 'inviter' && proof == null))) {
      final seedBytes = seed == null ? null : base64Decode(seed);
      if ((seedBytes ?? base64Decode(key!)).length != 32) {
        throw const FormatException('Invalid pairing secret length');
      }
      return _Session(
        role: PairingRole.values.byName(role),
        invite: PairingOffer(PairingPacket.parse(invite), PairingRole.inviter),
        response: response == null
            ? null
            : PairingOffer(
                PairingPacket.parse(response),
                PairingRole.responder,
              ),
        seed: seedBytes,
        proof: proof == null ? null : PairingPacket.parse(proof),
        relationshipKey: key,
        linkedAt: switch (data['linkedAt']) {
          null => null,
          int timestamp when key != null => DateTime.fromMillisecondsSinceEpoch(
            timestamp,
          ),
          _ => throw const FormatException(
            'Invalid relationship activation date',
          ),
        },
      );
    }
    throw const FormatException('Invalid pairing state');
  }

  final PairingOffer invite;
  final PairingOffer? response;
  final PairingRole role;
  final List<int>? seed;
  final PairingPacket? proof;
  final String? relationshipKey;
  final DateTime? linkedAt;

  bool get active => relationshipKey != null;
  PairingOffer get self => role == PairingRole.inviter ? invite : response!;
  PairingOffer? get peer => role == PairingRole.inviter ? response : invite;

  _Session withProof(PairingPacket proof) => _Session(
    invite: invite,
    response: response,
    role: role,
    seed: seed,
    proof: proof,
  );

  Future<PairingSecrets> secrets() => PairingSecrets.derive(
    invite: invite,
    response: response!,
    role: role,
    seed: seed!,
  );

  Map<String, Object?> toJson() => {
    'version': 1,
    'role': role.name,
    'invite': invite.packet.token,
    'response': response?.packet.token,
    'ephemeralSeed': seed == null ? null : base64Encode(seed!),
    'proof': proof?.token,
    'relationshipKey': relationshipKey,
    if (linkedAt != null) 'linkedAt': linkedAt!.millisecondsSinceEpoch,
  };
}

class ArchivedRelationship {
  const ArchivedRelationship._({
    required this.relationshipId,
    required this.peerId,
    required this._endedAt,
    required this._noticeContext,
    required this.messages,
    required this.reactions,
    required this.photos,
    this.albumOrganization = const AlbumOrganization(),
    required this.journal,
    required this.goals,
    required this._relationshipDates,
    this.capturedWhileActive = false,
    this.imported = false,
  });

  factory ArchivedRelationship._decode(Object? data) {
    if (data case {
      'relationshipId': String id,
      'peerId': String peer,
      'endedAt': int ended,
      'noticeContext': String? context,
    }) {
      return ArchivedRelationship._(
        relationshipId: id,
        peerId: peer,
        endedAt: ended,
        noticeContext: context,
        capturedWhileActive: data['capturedWhileActive'] == true,
        imported: data['imported'] == true,
        messages: data.containsKey('chat')
            ? ChatMessage.decodeHistory(data['chat'])
            : const [],
        reactions: switch (data['reactions']) {
          null => const {},
          Map<String, Object?> entries => Map.unmodifiable({
            for (final entry in entries.entries)
              if (entry.value case final int index
                  when index > 0 && index < CoupleReaction.values.length)
                entry.key: CoupleReaction.values[index],
          }),
          _ => throw const FormatException('Invalid archived reactions'),
        },
        relationshipDates: switch (data['relationshipDates']) {
          null => const [],
          List<Object?> items => List.unmodifiable(
            items.map(RelationshipMilestone.decode),
          ),
          _ => throw const FormatException(
            'Invalid archived relationship dates',
          ),
        },
        goals: switch (data['goals']) {
          null => const [],
          List<Object?> items => List.unmodifiable(
            items.map(SharedGoal.decode),
          ),
          _ => throw const FormatException('Invalid archived goals'),
        },
        journal: switch (data['journal']) {
          null => const [],
          List<Object?> items => List.unmodifiable(
            items.map(JournalEntry.decode),
          ),
          _ => throw const FormatException('Invalid archived journal'),
        },
        albumOrganization: AlbumOrganization.decode(data['albumOrganization']),
        photos: switch (data['photos']) {
          null => const [],
          List<Object?> items => List.unmodifiable(
            items.map(AlbumPhoto.restore),
          ),
          _ => throw const FormatException('Invalid archived album'),
        },
      );
    }
    throw const FormatException('Invalid archived relationship');
  }

  final String relationshipId;
  final String peerId;
  final int _endedAt;
  final String? _noticeContext;
  final List<ChatMessage> messages;
  final Map<String, CoupleReaction> reactions;
  final List<AlbumPhoto> photos;
  final AlbumOrganization albumOrganization;
  final List<JournalEntry> journal;
  final List<SharedGoal> goals;
  final List<RelationshipMilestone> _relationshipDates;
  final bool capturedWhileActive;
  final bool imported;

  List<RelationshipMilestone> get timeline => _timeline(
    [
      ..._relationshipDates,
      if (!capturedWhileActive)
        RelationshipMilestone(MilestoneKind.unlinked, endedAt),
    ],
    photos,
    journal,
  );

  DateTime get endedAt => DateTime.fromMillisecondsSinceEpoch(_endedAt);
  bool get endedLocally => _noticeContext != null;

  Map<String, Object?> _toJson({bool portable = false}) => {
    'relationshipId': relationshipId,
    'peerId': peerId,
    'endedAt': _endedAt,
    'noticeContext': portable ? null : _noticeContext,
    if (capturedWhileActive) 'capturedWhileActive': true,
    if (imported) 'imported': true,
    if (_relationshipDates.isNotEmpty)
      'relationshipDates': _relationshipDates
          .map((date) => date.encode())
          .toList(),
    if (goals.isNotEmpty) 'goals': goals.map((goal) => goal.encode()).toList(),
    if (journal.isNotEmpty)
      'journal': [
        for (final entry in journal)
          if (!portable || !entry.localOnly) entry.encode(),
      ],
    if (!albumOrganization.isEmpty)
      'albumOrganization': albumOrganization.encode(),
    if (photos.isNotEmpty)
      'photos': photos.map((photo) => photo.stored()).toList(),
    if (reactions.isNotEmpty)
      'reactions': reactions.map(
        (id, reaction) => MapEntry(id, reaction.index),
      ),
    if (messages.isNotEmpty)
      'chat': messages
          .map(
            (message) =>
                (portable ? message.update(message.state) : message).encode(),
          )
          .toList(),
  };
}

List<RelationshipMilestone> _timeline(
  List<RelationshipMilestone> dates,
  List<AlbumPhoto> photos,
  List<JournalEntry> journal,
) => List.unmodifiable(
  <RelationshipMilestone>[
    ...dates,
    for (final photo in photos)
      RelationshipMilestone(
        MilestoneKind.photo,
        photo.createdAt.toLocal(),
        title: photo.caption.isEmpty ? null : photo.caption,
        source: (kind: SharedItemKind.photo, id: photo.id),
      ),
    for (final entry in journal)
      if (!entry.localOnly)
        RelationshipMilestone(
          MilestoneKind.journal,
          entry.note.entryDate,
          title: entry.note.details.title.isEmpty
              ? null
              : entry.note.details.title,
          source: (kind: SharedItemKind.journal, id: entry.id),
        ),
  ]..sort(RelationshipMilestone.newestFirst),
);

class _Lifecycle {
  const _Lifecycle({
    this.session,
    this.archives = const [],
    this.counters = const {},
    this.messages = const [],
    this.activity = const CoupleActivity(),
    this.albumOrganization = const AlbumOrganization(),
    this.privateJournal = const [],
    this.syncCheckpoint = const SyncCheckpoint(),
  });

  factory _Lifecycle.decode(String stored) {
    final data = jsonDecode(stored);
    if (data case {'version': 1}) {
      return _Lifecycle(session: _Session.decode(data));
    }
    if (data case {
      'version': 2,
      'session': Object? session,
      'archives': List<Object?> archives,
    }) {
      return _Lifecycle(
        session: session == null ? null : _Session.decode(session),
        archives: List.unmodifiable(archives.map(ArchivedRelationship._decode)),
        messages: (data as Map<String, dynamic>).containsKey('chat')
            ? ChatMessage.decodeHistory(data['chat'])
            : const [],
        activity: data.containsKey('activity')
            ? CoupleActivity.decode(data['activity'])
            : const CoupleActivity(),
        albumOrganization: AlbumOrganization.decode(data['albumOrganization']),
        syncCheckpoint: SyncCheckpoint.decode(data['syncCheckpoint']),
        privateJournal: switch (data['privateJournal']) {
          null => const [],
          List<Object?> items => List.unmodifiable(
            items.map(JournalEntry.decode).where((entry) => entry.localOnly),
          ),
          _ => throw const FormatException('Invalid private journal'),
        },
        counters: {
          for (final transport in EncryptedTransport.values)
            if (data.containsKey(transport.name))
              transport: TransportCounters.decode(data[transport.name]),
        },
      );
    }
    throw const FormatException('Invalid relationship lifecycle');
  }

  final _Session? session;
  final List<ArchivedRelationship> archives;

  final Map<EncryptedTransport, TransportCounters> counters;
  final List<ChatMessage> messages;
  final CoupleActivity activity;
  final AlbumOrganization albumOrganization;
  final List<JournalEntry> privateJournal;
  final SyncCheckpoint syncCheckpoint;

  List<JournalEntry> get journalEntries => List.unmodifiable(
    <JournalEntry>[...activity.journalEntries(), ...privateJournal]
      ..sort(JournalEntry.newestFirst),
  );

  AlbumOrganization visibleAlbumOrganization(List<AlbumPhoto> photos) =>
      AlbumOrganization(
        collections: activity.albumCollections(
          photos.map((photo) => photo.id).toSet(),
          ownWinsTie: session?.role == PairingRole.inviter,
        ),
        favorites: albumOrganization.favorites,
      );

  TransportCounters countersFor(EncryptedTransport transport) =>
      counters[transport] ?? TransportCounters.empty;

  _Lifecycle withSession(_Session? session) {
    final sameActiveSession =
        session?.active == true &&
        session?.invite.sessionId == this.session?.invite.sessionId;
    return _Lifecycle(
      session: session,
      archives: archives,
      counters: sameActiveSession ? counters : const {},
      messages: sameActiveSession ? messages : const [],
      privateJournal: sameActiveSession ? privateJournal : const [],
      syncCheckpoint: sameActiveSession
          ? syncCheckpoint
          : const SyncCheckpoint(),
      activity: sameActiveSession ? activity : const CoupleActivity(),
      albumOrganization: sameActiveSession
          ? albumOrganization
          : const AlbumOrganization(),
    );
  }

  _Lifecycle withArchives(List<ArchivedRelationship> archives) => _Lifecycle(
    session: session,
    archives: archives,
    counters: counters,
    messages: messages,
    activity: activity,
    albumOrganization: albumOrganization,
    privateJournal: privateJournal,
    syncCheckpoint: syncCheckpoint,
  );

  _Lifecycle withCounters(
    EncryptedTransport transport,
    TransportCounters state,
  ) => _Lifecycle(
    session: session,
    archives: archives,
    counters: {...counters, transport: state},
    messages: messages,
    activity: activity,
    albumOrganization: albumOrganization,
    privateJournal: privateJournal,
    syncCheckpoint: syncCheckpoint,
  );

  _Lifecycle withMessages(List<ChatMessage> messages) => _Lifecycle(
    session: session,
    archives: archives,
    counters: counters,
    messages: messages,
    activity: activity,
    albumOrganization: albumOrganization,
    privateJournal: privateJournal,
    syncCheckpoint: syncCheckpoint,
  );

  _Lifecycle withActivity(CoupleActivity activity) => _Lifecycle(
    session: session,
    archives: archives,
    counters: counters,
    messages: messages,
    activity: activity,
    albumOrganization: albumOrganization,
    privateJournal: privateJournal,
    syncCheckpoint: syncCheckpoint,
  );

  _Lifecycle withAlbumOrganization(AlbumOrganization organization) =>
      _Lifecycle(
        session: session,
        archives: archives,
        counters: counters,
        messages: messages,
        activity: activity,
        albumOrganization: organization,
        privateJournal: privateJournal,
        syncCheckpoint: syncCheckpoint,
      );

  _Lifecycle withPrivateJournal(List<JournalEntry> entries) => _Lifecycle(
    session: session,
    archives: archives,
    counters: counters,
    messages: messages,
    activity: activity,
    albumOrganization: albumOrganization,
    privateJournal: List.unmodifiable(entries),
    syncCheckpoint: syncCheckpoint,
  );

  _Lifecycle withSyncCheckpoint(SyncCheckpoint checkpoint) => _Lifecycle(
    session: session,
    archives: archives,
    counters: counters,
    messages: messages,
    activity: activity,
    albumOrganization: albumOrganization,
    privateJournal: privateJournal,
    syncCheckpoint: checkpoint,
  );

  String encode() => jsonEncode({
    if (session?.active == true && !syncCheckpoint.isEmpty)
      'syncCheckpoint': syncCheckpoint.encode(),
    if (session?.active == true && !activity.isEmpty)
      'activity': activity.encode(),
    if (session?.active == true && !albumOrganization.isEmpty)
      'albumOrganization': albumOrganization.encode(),
    if (session?.active == true && privateJournal.isNotEmpty)
      'privateJournal': privateJournal.map((entry) => entry.encode()).toList(),
    'version': 2,
    'session': session?.toJson(),
    if (session?.active == true)
      for (final entry in counters.entries)
        entry.key.name: entry.value.toJson(),
    if (session?.active == true && messages.isNotEmpty)
      'chat': messages.map((message) => message.encode()).toList(),
    'archives': archives.map((archive) => archive._toJson()).toList(),
  });
}
