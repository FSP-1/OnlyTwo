import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../integration/shared_item_link.dart';
import '../album/album_organization.dart';
import '../album/album_photo.dart';
import '../calendar/shared_calendar_event.dart';

import '../goals/shared_goal.dart';
import '../journal/journal_entry.dart';
import 'shared_partner_profile.dart';

enum CoupleMood {
  none('Sin estado'),
  happy('De buen ánimo'),
  calm('Con calma'),
  talk('Con ganas de hablar'),
  hardDay('Día difícil'),
  space('Necesito espacio'),
  inLove('Enamorado'),
  tired('Cansado'),
  sad('Triste'),
  worried('Preocupado'),
  angry('Enfadado'),
  missYou('Te extraño');

  const CoupleMood(this.label);
  final String label;
}

const maxMoodNoteBytes = 46;

enum CoupleGesture {
  heart('Un corazón'),
  hug('Un abrazo'),
  kiss('Un beso'),
  thinking('Pienso en ti');

  const CoupleGesture(this.label);
  final String label;
}

enum CoupleReaction {
  none('Quitar reacción', ''),
  heart('Me encanta', '❤️'),
  hug('Abrazo', '🤗'),
  smile('Sonrisa', '😊');

  const CoupleReaction(this.label, this.emoji);
  final String label;
  final String emoji;
}

class CoupleEvent {
  const CoupleEvent({
    required this.id,
    required this.revision,
    required this.value,
    this.target,
    this.moodNote = '',
    this.gestureAt,
    this.link,
  }) : isCalendar = false,
       details = null,
       isAlbum = false,
       albumPart = null,
       isProfile = false,
       isJournal = false,
       journalNote = null,
       isGoal = false,
       goalDetails = null,
       albumChange = null;

  const CoupleEvent.calendar({
    required this.id,
    required this.revision,
    required String this.target,
    this.details,
  }) : moodNote = '',
       gestureAt = null,
       link = null,
       isCalendar = true,
       value = details == null ? 0 : 1,
       isAlbum = false,
       albumPart = null,
       isProfile = false,
       isJournal = false,
       journalNote = null,
       isGoal = false,
       goalDetails = null,
       albumChange = null;

  CoupleEvent.album({
    required this.id,
    required String this.target,
    this.albumPart,
    this.isProfile = false,
    this.revision = 1,
  }) : moodNote = '',
       gestureAt = null,
       link = null,
       isCalendar = false,
       details = null,
       isAlbum = true,
       value = albumPart?.index ?? 0,
       isJournal = false,
       journalNote = null,
       isGoal = false,
       goalDetails = null,
       albumChange = null;

  const CoupleEvent.journal({
    required this.id,
    required this.revision,
    required String this.target,
    this.journalNote,
  }) : moodNote = '',
       gestureAt = null,
       link = null,
       isCalendar = false,
       details = null,
       isAlbum = false,
       albumPart = null,
       isProfile = false,
       isJournal = true,
       value = journalNote == null ? 0 : 1,
       isGoal = false,
       goalDetails = null,
       albumChange = null;

  CoupleEvent.goal({
    required this.id,
    required this.revision,
    required String this.target,
    this.goalDetails,
  }) : moodNote = '',
       gestureAt = null,
       link = null,
       isCalendar = false,
       details = null,
       isAlbum = false,
       albumPart = null,
       isProfile = false,
       isJournal = false,
       journalNote = null,
       isGoal = true,
       albumChange = null,
       value = goalDetails == null ? 0 : (goalDetails.completed ? 2 : 1);

  const CoupleEvent.collection({
    required this.id,
    required this.revision,
    required String this.target,
    required AlbumCollectionChange change,
  }) : moodNote = '',
       gestureAt = null,
       link = null,
       albumChange = change,
       value = 0,
       isCalendar = false,
       details = null,
       isAlbum = false,
       albumPart = null,
       isProfile = false,
       isJournal = false,
       journalNote = null,
       isGoal = false,
       goalDetails = null;

  static const _marker = 0xff;
  static const _moodType = 1;
  static const _reactionType = 2;
  static const _calendarType = 3;
  static const _albumPartType = 4;
  static const _albumRemovalType = 5;
  static const _journalType = 6;
  static const _goalType = 7;
  static const _profilePartType = 8;
  static const _plannedGoalType = 9;
  static const _detailedJournalType = 10;
  static const _collectionType = 11;
  static const _moodNoteType = 12;
  static const _gestureType = 13;
  static const _linkType = 14;
  static const _headerLength = 23;
  static const _uuidLength = 16;

  final String id;
  final int revision;
  final int value;
  final String? target;

  final bool isCalendar;
  final CalendarDetails? details;
  final bool isAlbum;
  final AlbumPart? albumPart;
  final bool isProfile;

  final bool isJournal;
  final JournalNote? journalNote;

  final bool isGoal;
  final GoalDetails? goalDetails;
  final AlbumCollectionChange? albumChange;
  final String moodNote;
  final int? gestureAt;
  final SharedItemLink? link;

  CoupleGesture? get gesture =>
      gestureAt == null ? null : CoupleGesture.values[value];

  bool get isSharedAlbum => (isAlbum && !isProfile) || albumChange != null;

  bool get requiresNearby =>
      isAlbum || albumChange != null || isJournal || isGoal || link != null;

  static String goalScope(String id) => 'goal:$id';

  static String journalScope(String id) => 'journal:$id';

  static String calendarScope(String id) => 'calendar:$id';

  static String albumScope(String id, int? index) =>
      'album:$id:${index ?? 'removed'}';

  static String collectionScope(String id, [String? photoId]) =>
      'collection:$id:${photoId ?? ''}';

  String get scope {
    if (link case final link?) return link.scope;
    if (gestureAt != null) return 'gesture:$id';
    if (albumChange case final change?) {
      return collectionScope(target!, change.photoId);
    }
    if (isGoal) return goalScope(target!);
    if (isJournal) return journalScope(target!);
    if (isProfile) return 'profile:$revision:${albumPart!.index}';
    if (isAlbum) return albumScope(target!, albumPart?.index);
    return isCalendar ? calendarScope(target!) : target ?? '';
  }

  bool sameOperation(CoupleEvent other) =>
      id == other.id &&
      revision == other.revision &&
      base64Encode(encode()) == base64Encode(other.encode());

  CoupleMood get mood => CoupleMood.values[value];
  CoupleReaction get reaction => CoupleReaction.values[value];

  static bool matches(List<int> bytes) =>
      bytes.length > _uuidLength && bytes[_uuidLength] == _marker;

  static CoupleEvent? decode(List<int> bytes) {
    if (!matches(bytes) || bytes.length < _headerLength || !_isUuid(bytes, 0)) {
      return null;
    }
    final value = bytes[22];
    final revision = ByteData.sublistView(Uint8List.fromList(bytes))
        .getUint32(18);
    if (revision == 0) return null;
    switch (bytes[17]) {
      case _moodType
          when bytes.length == _headerLength &&
              value < CoupleMood.values.length:
        return CoupleEvent(
          id: Uuid.unparse(bytes),
          revision: revision,
          value: value,
        );
      case _moodNoteType
          when value > 0 &&
              value < CoupleMood.values.length &&
              bytes.length > _headerLength &&
              bytes.length <= _headerLength + maxMoodNoteBytes:
        try {
          final note = utf8.decode(bytes.sublist(_headerLength)).trim();
          if (note.isEmpty) return null;
          return CoupleEvent(
            id: Uuid.unparse(bytes),
            revision: revision,
            value: value,
            moodNote: note,
          );
        } on FormatException {
          return null;
        }
      case _gestureType
          when revision == 1 &&
              value < CoupleGesture.values.length &&
              bytes.length == _headerLength + 4:
        return CoupleEvent(
          id: Uuid.unparse(bytes),
          revision: revision,
          value: value,
          gestureAt: ByteData.sublistView(Uint8List.fromList(bytes))
              .getUint32(_headerLength),
        );
      case _reactionType
          when bytes.length == _headerLength + _uuidLength &&
              value < CoupleReaction.values.length &&
              _isUuid(bytes, _headerLength):
        return CoupleEvent(
          id: Uuid.unparse(bytes),
          revision: revision,
          value: value,
          target: Uuid.unparse(bytes, offset: _headerLength),
        );
      case _calendarType
          when bytes.length >= _headerLength + _uuidLength &&
              _isUuid(bytes, _headerLength):
        final dataOffset = _headerLength + _uuidLength;
        CalendarDetails? details;
        if (value == 1 && bytes.length > dataOffset + 4) {
          final packedDay = ByteData.sublistView(Uint8List.fromList(bytes))
              .getUint32(dataOffset);
          details = CalendarDetails.fromWire(
            packedDay,
            bytes.sublist(dataOffset + 4),
          );
          if (details == null) return null;
        } else if (value != 0 || bytes.length != dataOffset) {
          return null;
        }
        return CoupleEvent.calendar(
          id: Uuid.unparse(bytes),
          revision: revision,
          target: Uuid.unparse(bytes, offset: _headerLength),
          details: details,
        );
      case _goalType || _plannedGoalType
          when bytes.length >= _headerLength + _uuidLength &&
              _isUuid(bytes, _headerLength):
        final offset = _headerLength + _uuidLength;
        final extended = bytes[17] == _plannedGoalType;
        GoalDetails? goal;
        if (value == 1 || value == 2) {
          goal = GoalDetails.decodePayload(
            bytes.sublist(offset),
            completed: value == 2,
            extended: extended,
          );
          if (goal == null) return null;
        } else if (extended || value != 0 || bytes.length != offset) {
          return null;
        }
        return CoupleEvent.goal(
          id: Uuid.unparse(bytes),
          revision: revision,
          target: Uuid.unparse(bytes, offset: _headerLength),
          goalDetails: goal,
        );
      case _journalType || _detailedJournalType
          when bytes.length >= _headerLength + _uuidLength &&
              _isUuid(bytes, _headerLength):
        final offset = _headerLength + _uuidLength;
        final extended = bytes[17] == _detailedJournalType;
        JournalNote? note;
        if (value == 1 && bytes.length > offset + 4) {
          final seconds = ByteData.sublistView(Uint8List.fromList(bytes))
              .getUint32(offset);
          note = JournalNote.decodePayload(
            seconds,
            bytes.sublist(offset + 4),
            extended: extended,
          );
          if (note == null) return null;
        } else if (extended || value != 0 || bytes.length != offset) {
          return null;
        }
        return CoupleEvent.journal(
          id: Uuid.unparse(bytes),
          revision: revision,
          target: Uuid.unparse(bytes, offset: _headerLength),
          journalNote: note,
        );
      case _linkType when bytes.length == _headerLength + 34 && value <= 1:
        final first = bytes[_headerLength];
        final second = bytes[_headerLength + 17];
        final kinds = SharedItemKind.values;
        if (first >= kinds.length ||
            second >= kinds.length ||
            first == second ||
            !_isUuid(bytes, _headerLength + 1) ||
            !_isUuid(bytes, _headerLength + 18)) {
          return null;
        }
        return CoupleEvent(
          id: Uuid.unparse(bytes),
          revision: revision,
          value: value,
          link: SharedItemLink(
            (
              kind: kinds[first],
              id: Uuid.unparse(bytes, offset: _headerLength + 1),
            ),
            (
              kind: kinds[second],
              id: Uuid.unparse(bytes, offset: _headerLength + 18),
            ),
          ),
        );
      case _collectionType
          when bytes.length >= _headerLength + _uuidLength &&
              _isUuid(bytes, _headerLength):
        final offset = _headerLength + _uuidLength;
        AlbumCollectionChange change;
        if (value == 0 && bytes.length == offset) {
          change = const AlbumCollectionChange.remove();
        } else if (value == 2 &&
            bytes.length == offset + _uuidLength &&
            _isUuid(bytes, offset)) {
          change = AlbumCollectionChange.add(
            Uuid.unparse(bytes, offset: offset),
          );
        } else if (value == 1 &&
            bytes.length > offset &&
            bytes.length <= offset + maxAlbumNameLength * 4) {
          try {
            final title = utf8.decode(bytes.sublist(offset)).trim();
            if (title.isEmpty || title.runes.length > maxAlbumNameLength) {
              return null;
            }
            change = AlbumCollectionChange.rename(title);
          } on FormatException {
            return null;
          }
        } else {
          return null;
        }
        return CoupleEvent.collection(
          id: Uuid.unparse(bytes),
          revision: revision,
          target: Uuid.unparse(bytes, offset: _headerLength),
          change: change,
        );
      case _albumPartType || _profilePartType
          when (bytes[17] == _profilePartType || revision == 1) &&
              bytes.length > _headerLength + _uuidLength + 1 &&
              _isUuid(bytes, _headerLength):
        final dataOffset = _headerLength + _uuidLength;
        final part = AlbumPart.decode(
          value,
          bytes[dataOffset],
          bytes.sublist(dataOffset + 1),
        );
        if (part == null) return null;
        return CoupleEvent.album(
          id: Uuid.unparse(bytes),
          target: Uuid.unparse(bytes, offset: _headerLength),
          albumPart: part,
          isProfile: bytes[17] == _profilePartType,
          revision: revision,
        );
      case _albumRemovalType
          when revision == 1 &&
              value == 0 &&
              bytes.length == _headerLength + _uuidLength &&
              _isUuid(bytes, _headerLength):
        return CoupleEvent.album(
          id: Uuid.unparse(bytes),
          target: Uuid.unparse(bytes, offset: _headerLength),
        );
      default:
        return null;
    }
  }

  Uint8List encode() {
    final targetId = target;
    final relation = link;
    final linkBytes = relation == null
        ? const <int>[]
        : [
            relation.first.kind.index,
            ...Uuid.parse(relation.first.id),
            relation.second.kind.index,
            ...Uuid.parse(relation.second.id),
          ];
    final calendar = details;
    final part = albumPart;
    final note = journalNote;
    final goal = goalDetails;
    final collection = albumChange;
    final emotionalNote = utf8.encode(moodNote);
    final gestureSeconds = gestureAt;
    final collectionBytes = switch ((collection?.name, collection?.photoId)) {
      (final String title, _) => utf8.encode(title),
      (_, final String id) => Uuid.parse(id),
      _ => const <int>[],
    };
    final goalPayload = goal?.encodePayload() ?? const <int>[];
    final journalPayload = note?.payload() ?? const <int>[];
    final title = calendar == null
        ? const <int>[]
        : utf8.encode(calendar.title);
    final dataOffset = _headerLength + (targetId == null ? 0 : _uuidLength);
    final bytes = Uint8List(
      dataOffset +
          (calendar == null ? 0 : 4 + title.length) +
          (part == null ? 0 : 1 + part.bytes.length) +
          (note == null ? 0 : 4 + journalPayload.length) +
          goalPayload.length +
          linkBytes.length +
          collectionBytes.length +
          emotionalNote.length +
          (gestureSeconds == null ? 0 : 4),
    );
    bytes.setRange(0, _uuidLength, Uuid.parse(id));
    bytes[16] = _marker;
    bytes[17] = relation != null
        ? _linkType
        : gestureSeconds != null
        ? _gestureType
        : emotionalNote.isNotEmpty
        ? _moodNoteType
        : collection != null
        ? _collectionType
        : isGoal
        ? (goal?.hasPlanning == true ? _plannedGoalType : _goalType)
        : isJournal
        ? (note?.extended == true ? _detailedJournalType : _journalType)
        : isAlbum
        ? (isProfile
              ? _profilePartType
              : part == null
              ? _albumRemovalType
              : _albumPartType)
        : isCalendar
        ? _calendarType
        : targetId == null
        ? _moodType
        : _reactionType;
    final numbers = ByteData.sublistView(bytes);
    numbers.setUint32(18, revision);
    bytes[22] = collection?.kind ?? value;
    if (targetId != null) {
      bytes.setRange(_headerLength, dataOffset, Uuid.parse(targetId));
    }
    if (calendar != null) {
      numbers.setUint32(dataOffset, calendar.packedDay);
      bytes.setRange(dataOffset + 4, bytes.length, title);
    }
    if (gestureSeconds != null) numbers.setUint32(dataOffset, gestureSeconds);
    if (emotionalNote.isNotEmpty) {
      bytes.setRange(dataOffset, bytes.length, emotionalNote);
    }
    if (relation != null) bytes.setRange(dataOffset, bytes.length, linkBytes);
    if (collectionBytes.isNotEmpty) {
      bytes.setRange(dataOffset, bytes.length, collectionBytes);
    }
    if (goalPayload.isNotEmpty) {
      bytes.setRange(dataOffset, bytes.length, goalPayload);
    }
    if (note != null) {
      numbers.setUint32(dataOffset, note.createdSeconds);
      bytes.setRange(dataOffset + 4, bytes.length, journalPayload);
    }
    if (part != null) {
      bytes[dataOffset] = part.total;
      bytes.setRange(dataOffset + 1, bytes.length, part.bytes);
    }
    return bytes;
  }

  static bool _isUuid(List<int> bytes, int offset) =>
      bytes[offset + 6] & 0xf0 == 0x40 && bytes[offset + 8] & 0xc0 == 0x80;
}

class PendingCoupleEvent {
  const PendingCoupleEvent(this.event, {required this.pending});

  factory PendingCoupleEvent.decode(Object? stored) {
    if (stored case [String encoded, bool pending]) {
      final event = CoupleEvent.decode(base64Decode(encoded));
      if (event != null) return PendingCoupleEvent(event, pending: pending);
    }
    throw const FormatException('Invalid couple activity entry');
  }

  final CoupleEvent event;
  final bool pending;

  List<Object> encode() => [base64Encode(event.encode()), pending];
}

class CoupleActivity {
  const CoupleActivity({this.own = const {}, this.peer = const {}});

  factory CoupleActivity.decode(Object? stored) {
    if (stored case [List<Object?> own, List<Object?> peer]) {
      return CoupleActivity(own: _decodeEvents(own), peer: _decodeEvents(peer));
    }
    throw const FormatException('Invalid couple activity');
  }

  final Map<String, PendingCoupleEvent> own;
  final Map<String, PendingCoupleEvent> peer;

  CoupleMood get ownMood => own['']?.event.mood ?? CoupleMood.none;
  CoupleMood get peerMood => peer['']?.event.mood ?? CoupleMood.none;
  String get ownMoodNote => own['']?.event.moodNote ?? '';
  String get peerMoodNote => peer['']?.event.moodNote ?? '';
  bool get ownGesturePending =>
      own.values.any((entry) => entry.pending && entry.event.gestureAt != null);

  CoupleGesture? get latestPeerGesture {
    CoupleEvent? latest;
    for (final entry in peer.values) {
      final gesture = entry.event;
      final sent = gesture.gestureAt;
      if (sent == null) continue;
      if (latest == null || sent >= latest.gestureAt!) latest = gesture;
    }
    return latest?.gesture;
  }

  bool get ownMoodPending => own['']?.pending ?? false;
  bool get isEmpty => own.isEmpty && peer.isEmpty;

  CoupleReaction reactionFor(String id, {required bool incoming}) =>
      (incoming ? own : peer)[id]?.event.reaction ?? CoupleReaction.none;

  CoupleEvent? calendarEvent(String id, {required bool ownWinsTie}) {
    final scope = CoupleEvent.calendarScope(id);
    final local = own[scope]?.event;
    final remote = peer[scope]?.event;
    if (local == null) return remote;
    if (remote == null) return local;
    if (local.details == null && remote.details != null) return local;
    if (remote.details == null && local.details != null) return remote;
    if (local.revision == remote.revision) return ownWinsTie ? local : remote;
    return local.revision > remote.revision ? local : remote;
  }

  List<SharedCalendarEvent> calendarEvents({required bool ownWinsTie}) {
    final ids = {
      for (final entry in [...own.values, ...peer.values])
        if (entry.event.isCalendar) entry.event.target!,
    };
    final events = <SharedCalendarEvent>[];
    for (final id in ids) {
      final details = calendarEvent(id, ownWinsTie: ownWinsTie)?.details;
      if (details != null) events.add(SharedCalendarEvent(id, details));
    }
    events.sort((left, right) {
      final byDay = left.details.day.compareTo(right.details.day);
      if (byDay != 0) return byDay;
      final byTitle = left.details.title.compareTo(right.details.title);
      return byTitle == 0 ? left.id.compareTo(right.id) : byTitle;
    });
    return List.unmodifiable(events);
  }

  bool albumRemoved(String id, {required bool incoming}) =>
      (incoming ? peer : own).containsKey(CoupleEvent.albumScope(id, null));

  List<AlbumPart> albumParts(String id, {required bool incoming}) => [
    for (final entry in (incoming ? peer : own).values)
      if (entry.event.albumPart case final AlbumPart part
          when entry.event.target == id && !entry.event.isProfile)
        part,
  ];

  AlbumPhoto? albumPhoto(String id, {required bool incoming}) => _assemblePhoto(
    id,
    albumParts(id, incoming: incoming),
    incoming: incoming,
  );

  CoupleEvent? collectionHeader(String id, {required bool ownWinsTie}) {
    final scope = CoupleEvent.collectionScope(id);
    final local = own[scope]?.event;
    final remote = peer[scope]?.event;
    if (local == null) return remote;
    if (remote == null) return local;
    if (local.albumChange!.removed) return local;
    if (remote.albumChange!.removed) return remote;
    if (local.revision == remote.revision) return ownWinsTie ? local : remote;
    return local.revision > remote.revision ? local : remote;
  }

  List<AlbumCollection> albumCollections(
    Set<String> availablePhotos, {
    required bool ownWinsTie,
  }) {
    final ids = <String>{};
    final members = <String, Set<String>>{};
    for (final entry in [...own.values, ...peer.values]) {
      final change = entry.event.albumChange;
      if (change == null) continue;
      final id = entry.event.target!;
      final photo = change.photoId;
      if (photo == null) {
        ids.add(id);
      } else if (availablePhotos.contains(photo)) {
        (members[id] ??= {}).add(photo);
      }
    }
    return List.unmodifiable([
      for (final id in ids)
        if (collectionHeader(id, ownWinsTie: ownWinsTie)?.albumChange?.name
            case final name?)
          AlbumCollection(
            id,
            name,
            Set.unmodifiable(members[id] ?? const <String>{}),
          ),
    ]);
  }

  CoupleEvent? goalEvent(String id, {required bool ownWinsTie}) {
    final scope = CoupleEvent.goalScope(id);
    final ours = own[scope]?.event;
    final theirs = peer[scope]?.event;
    if (ours == null) return theirs;
    if (theirs == null) return ours;
    if (ours.goalDetails == null) return ours;
    if (theirs.goalDetails == null) return theirs;
    if (ours.revision == theirs.revision) return ownWinsTie ? ours : theirs;
    return ours.revision > theirs.revision ? ours : theirs;
  }

  List<SharedGoal> goals({required bool ownWinsTie}) {
    final ids = {
      for (final entry in [...own.values, ...peer.values])
        if (entry.event.isGoal) entry.event.target!,
    };
    final goals =
        [
          for (final id in ids)
            if (goalEvent(id, ownWinsTie: ownWinsTie)?.goalDetails
                case final details?)
              SharedGoal(id, details),
        ]..sort((a, b) {
          final title = a.details.title.toLowerCase().compareTo(
            b.details.title.toLowerCase(),
          );
          return title == 0 ? a.id.compareTo(b.id) : title;
        });
    return List.unmodifiable(goals);
  }

  List<JournalEntry> journalEntries() {
    final entries = [
      for (final (events, incoming) in [(own, false), (peer, true)])
        for (final entry in events.values)
          if (entry.event.journalNote case final note?)
            JournalEntry(entry.event.target!, note, incoming: incoming),
    ]..sort(JournalEntry.newestFirst);
    return List.unmodifiable(entries);
  }

  List<AlbumPhoto> albumPhotos() {
    final photos = [
      ..._albumPhotos(own, incoming: false),
      ..._albumPhotos(peer, incoming: true),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(photos);
  }

  static Iterable<AlbumPhoto> _albumPhotos(
    Map<String, PendingCoupleEvent> entries, {
    required bool incoming,
  }) sync* {
    final groups = <String, List<AlbumPart>>{};
    for (final entry in entries.values) {
      final part = entry.event.albumPart;
      if (part != null && !entry.event.isProfile) {
        groups.putIfAbsent(entry.event.target!, () => []).add(part);
      }
    }
    for (final group in groups.entries) {
      final photo = _assemblePhoto(group.key, group.value, incoming: incoming);
      if (photo != null) yield photo;
    }
  }

  static AlbumPhoto? _assemblePhoto(
    String id,
    List<AlbumPart> parts, {
    required bool incoming,
  }) {
    if (parts.isEmpty || parts.length != parts.first.total) return null;
    parts.sort((left, right) => left.index.compareTo(right.index));
    for (var index = 0; index < parts.length; index++) {
      if (parts[index].index != index || parts[index].total != parts.length) {
        return null;
      }
    }
    return AlbumPhoto.decode(id, [
      for (final part in parts) ...part.bytes,
    ], incoming: incoming);
  }

  Iterable<PendingCoupleEvent> profileParts({required bool incoming}) =>
      (incoming ? peer : own).values.where((entry) => entry.event.isProfile);

  ({int revision, SharedPartnerProfile profile})? sharedProfile({
    required bool incoming,
  }) {
    final groups = <int, List<AlbumPart>>{};
    for (final entry in profileParts(incoming: incoming)) {
      groups
          .putIfAbsent(entry.event.revision, () => [])
          .add(entry.event.albumPart!);
    }
    final revisions = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final revision in revisions) {
      final profile = SharedPartnerProfile.assemble(groups[revision]!);
      if (profile != null) return (revision: revision, profile: profile);
    }
    return null;
  }

  CoupleActivity withProfileParts(
    Iterable<PendingCoupleEvent> parts, {
    required bool incoming,
  }) {
    final entries = incoming ? peer : own;
    final merged = Map<String, PendingCoupleEvent>.unmodifiable({
      for (final entry in entries.entries)
        if (!entry.value.event.isProfile) entry.key: entry.value,
      for (final part in parts) part.event.scope: part,
    });
    return incoming
        ? CoupleActivity(own: own, peer: merged)
        : CoupleActivity(own: merged, peer: peer);
  }

  CoupleActivity removeAlbumPhoto(CoupleEvent event, {required bool incoming}) {
    final entries = incoming ? peer : own;
    final updated = Map<String, PendingCoupleEvent>.unmodifiable({
      for (final entry in entries.entries)
        if (!entry.value.event.isAlbum ||
            entry.value.event.isProfile ||
            entry.value.event.target != event.target)
          entry.key: entry.value,
      event.scope: PendingCoupleEvent(event, pending: true),
    });
    return incoming
        ? CoupleActivity(own: own, peer: updated)
        : CoupleActivity(own: updated, peer: peer);
  }

  CoupleActivity set(
    CoupleEvent event, {
    required bool incoming,
    required bool pending,
  }) {
    final entry = PendingCoupleEvent(event, pending: pending);
    return incoming
        ? CoupleActivity(
            own: own,
            peer: Map.unmodifiable({...peer, event.scope: entry}),
          )
        : CoupleActivity(
            own: Map.unmodifiable({...own, event.scope: entry}),
            peer: peer,
          );
  }

  static Map<String, PendingCoupleEvent> _decodeEvents(List<Object?> values) =>
      Map.unmodifiable({
        for (final entry in values.map(PendingCoupleEvent.decode))
          entry.event.scope: entry,
      });

  List<Object> encode() => [
    own.values.map((entry) => entry.encode()).toList(),
    peer.values.map((entry) => entry.encode()).toList(),
  ];
}
