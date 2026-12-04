part of '../main.dart';

/// The source remains in the ordinary slot. This one auxiliary record retains
/// its open child Analysis/editor chain using the existing atomic writer.
class AnalysisChildCheckpoints {
  AnalysisChildCheckpoints._(
    this._root,
    this._store,
    this._sourceId,
    this._sourceVisit,
    this._sourceKind,
    this._frames, {
    this.hadUnreadable = false,
  });

  // Technical work bounds, not owner-selected PGN grammar limits. Admission
  // fails before opening another child; existing frames are never truncated.
  static const maxFrames = 64;
  static const maxBytes = 32 * 1024 * 1024;
  final SessionRepository _root, _store;
  final String _sourceId, _sourceVisit, _sourceKind;
  final bool hadUnreadable;
  List<Map<String, dynamic>> _frames;
  int get length => _frames.length;
  Map<String, dynamic> frameAt(int index) => _snapshot(_frames[index]);

  List<Map<String, dynamic>> get frames =>
      List.unmodifiable(_frames.map(_snapshot));
  static Map<String, dynamic> _snapshot(Map value) =>
      Map<String, dynamic>.from(SessionRepository._detach(value) as Map);

  static Future<AnalysisChildCheckpoints> create(Map sourceCheckpoint) async {
    final root = await ActiveSessionStore.repository;
    return root._serial(() async {
      final owner = (await _sourceContext(
        root,
        sourceCheckpoint,
        create: true,
      ))!;
      final directory = Directory('${root.directory.path}/analysis-children');
      final store = root._inWorker
          ? SessionRepository._worker(directory, readByteLimit: maxBytes + 1024)
          : SessionRepository(directory, readByteLimit: maxBytes + 1024);
      await _readData(store); // Preflight even when replacing a stale chain.
      return AnalysisChildCheckpoints._(
        root,
        store,
        owner.$1,
        owner.$2,
        owner.$3,
        [],
        hadUnreadable: _takeUnreadableNotice(root, store),
      );
    });
  }

  static Future<AnalysisChildCheckpoints?> load(Map sourceCheckpoint) async {
    final root = await ActiveSessionStore.repository;
    return root._serial(() async {
      final owner = await _sourceContext(root, sourceCheckpoint);
      if (owner == null) return null;
      final directory = Directory('${root.directory.path}/analysis-children');
      final store = root._inWorker
          ? SessionRepository._worker(directory, readByteLimit: maxBytes + 1024)
          : SessionRepository(directory, readByteLimit: maxBytes + 1024);
      final data = await _readData(store);
      final unreadable = _takeUnreadableNotice(root, store);
      if (data == null) {
        if (unreadable) {
          throw const FormatException(
            'Saved Analysis children are unreadable.',
          );
        }
        return null;
      }
      if (data['sourceId'] != owner.$1 ||
          data['sourceVisit'] != owner.$2 ||
          data['sourceType'] != owner.$3) {
        return null;
      }
      final frames = (data['frames'] as List)
          .map((frame) => _snapshot(frame as Map))
          .toList();
      if (frames.length > maxFrames) {
        throw const FormatException('Too many Analysis children.');
      }
      for (final frame in frames) {
        _validateFrame(frame, restoring: true);
      }
      return AnalysisChildCheckpoints._(
        root,
        store,
        owner.$1,
        owner.$2,
        owner.$3,
        frames,
        hadUnreadable: unreadable,
      );
    });
  }

  static bool _takeUnreadableNotice(
    SessionRepository root,
    SessionRepository store,
  ) {
    final pending = store.takeUnreadableNotice();
    var unseen = false;
    for (final path in store._noticedUnreadable) {
      unseen = root._noticedUnreadable.add(path) || unseen;
    }
    return pending && unseen;
  }

  static Future<(String, String, String)?> _sourceContext(
    SessionRepository root,
    Map source, {
    bool create = false,
  }) async {
    validateSessionSchema(source);
    final entry = await root._read(root._active);
    final data = entry?['data'];
    if (data is! Map ||
        !SessionRepository._isAnalysisSource(data) ||
        data['type'] != source['type']) {
      throw const FormatException('Analysis source checkpoint changed.');
    }
    var visit = entry!['analysisVisit'];
    if (visit is! String || visit.isEmpty) {
      if (!create) return null; // Never write merely to reopen a legacy source.
      visit = SessionRepository._newAnalysisVisit();
      await root._write(root._active, {...entry, 'analysisVisit': visit});
    }
    return (entry['id'] as String, visit, data['type'] as String);
  }

  bool _ownsSource(Map<String, dynamic>? envelope) =>
      envelope?['id'] == _sourceId &&
      envelope?['analysisVisit'] == _sourceVisit &&
      (envelope?['data'] as Map?)?['type'] == _sourceKind;

  bool _ownsFrames(Map data) =>
      data['sourceId'] == _sourceId &&
      data['sourceVisit'] == _sourceVisit &&
      data['sourceType'] == _sourceKind;

  Future<void> saveFrame(
    int index,
    Map frame, {
    bool discardDescendants = false,
  }) {
    // Existing frames are already private detached snapshots. Copy the list,
    // keeping queued payloads stable without recloning every ancestor's PGN.
    final next = discardDescendants
        ? _frames.take(index + 1).toList()
        : List<Map<String, dynamic>>.of(_frames);
    final captured = _snapshot(frame); // Capture before any await/queued write.
    _validateFrame(captured);
    if (index < 0 || index > next.length || index >= maxFrames) {
      throw const FormatException('Invalid Analysis child index.');
    }
    if (index == next.length) {
      next.add(captured);
    } else {
      next[index] = captured;
    }
    final data = _payload(next);
    _frames = next;
    return _root._serial(() async {
      final source = await _root._read(_root._active);
      if (!_ownsSource(source)) {
        throw const FormatException('Analysis source checkpoint changed.');
      }
      await _store.save(data);
    });
  }

  Future<void> truncate(int length) {
    if (length < 0 || length > _frames.length) {
      throw const FormatException('Invalid Analysis child prefix.');
    }
    final next = _frames.take(length).toList();
    final data = _payload(next);
    _frames = next;
    return _root._serial(() async {
      final current = await _readData(_store);
      if (current == null || !_ownsFrames(current)) return;
      // Home may already have replaced the main slot. Zero cleanup owns only
      // this exact auxiliary visit, so it cannot delete a newer child chain.
      if (next.isEmpty) {
        await _store.startNew();
      } else {
        final source = await _root._read(_root._active);
        if (!_ownsSource(source)) return;
        await _store.save(data);
      }
    });
  }

  Map<String, Object?> _payload(List<Map<String, dynamic>> frames) {
    final data = <String, Object?>{
      'schema': 1,
      'type': 'analysis-children',
      'version': 1,
      'sourceId': _sourceId,
      'sourceVisit': _sourceVisit,
      'sourceType': _sourceKind,
      'frames': frames,
    };
    if (utf8.encode(jsonEncode(data)).length > maxBytes) {
      throw const FormatException('Analysis child checkpoints are too large.');
    }
    return data;
  }

  static void _validateFrame(Map frame, {bool restoring = false}) {
    if (frame['kind'] == 'analysis' && frame['checkpoint'] is Map) {
      final checkpoint = frame['checkpoint'] as Map;
      if (checkpoint['type'] != 'analysis') {
        throw const FormatException('Invalid Analysis child checkpoint.');
      }
      validateSessionSchema(checkpoint, checkSetup: restoring);
      if (restoring) {
        final tree = readSessionTree(
          Map<String, dynamic>.from(checkpoint),
          (checkpoint['session'] as Map?)?['pgn'] as String?,
        );
        tree.readPath(checkpoint['currentPath']);
        if (checkpoint['currentFen'] case final String fen) {
          AnalysisSession.validateFen(fen);
        }
      }
    } else if (frame['kind'] == 'editor' &&
        frame['fen'] is String &&
        frame['flipped'] is bool) {
      BoardEditorDraft(
        frame['fen'] as String,
      ); // Incomplete editable boards are valid drafts.
    } else if (frame['kind'] == 'chooser') {
      final games = frame['games'];
      final offset = frame['offset'];
      if (games is! List ||
          games.isEmpty ||
          games.any((game) => game is! String) ||
          frame['query'] is! String ||
          offset is! num ||
          !offset.isFinite ||
          offset < 0) {
        throw const FormatException('Invalid saved PGN chooser.');
      }
      var bytes = 0;
      for (final game in games.cast<String>()) {
        bytes += utf8.encode(game).length;
        if (bytes > AnalysisSession.maxPgnBytes) {
          throw const FormatException('PGN collection is too large.');
        }
      }
    } else {
      throw const FormatException('Invalid Analysis child frame.');
    }
  }

  static Future<Map<String, dynamic>?> _readData(
    SessionRepository store,
  ) async {
    final data = await store.load();
    if (data == null) return null;
    if (utf8.encode(jsonEncode(data)).length > maxBytes ||
        data['type'] != 'analysis-children' ||
        data['sourceId'] is! String ||
        data['frames'] is! List) {
      throw const FormatException('Invalid Analysis child checkpoints.');
    }
    return data;
  }
}
