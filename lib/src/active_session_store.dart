part of '../main.dart';

class ActiveSessionStore {
  static const _key = 'activeSessionV1';
  static Future<SessionRepository>? _repository;
  static SessionRepository? _testRepository;
  static SessionRepository? _testDrillRepository;
  static bool _legacyUnreadableSeen = false;
  static bool _legacyUnreadableNotice = false;

  static Future<bool> takeUnreadableNotice() async {
    final fileNotice = (await repository).takeUnreadableNotice();
    final legacyNotice = _legacyUnreadableNotice;
    _legacyUnreadableNotice = false;
    return fileNotice || legacyNotice;
  }

  static Future<void> showUnreadableNotice(BuildContext context) async {
    if (!await takeUnreadableNotice() || !context.mounted) return;
    showPreservedDataNotice(context);
  }

  static void showPreservedDataNotice(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n(context).savedGameVersionUnsupported),
            showCloseIcon: true,
          ),
        );
      }
    });
  }

  /// Debug-only override for exercising real file storage in host tests.
  @visibleForTesting
  static void setTestRepository(
    SessionRepository? store, {
    SessionRepository? drillRepository,
  }) {
    assert(() {
      _testRepository = store;
      _testDrillRepository = drillRepository;
      _legacyUnreadableSeen = false;
      _legacyUnreadableNotice = false;
      return true;
    }());
  }

  static Future<bool> _validateLegacyCheckpoint({
    SharedPreferences? preferences,
    bool checkSetup = true,
  }) async {
    final source = (preferences ?? await SharedPreferences.getInstance())
        .getString(_key);
    if (source == null) return true;
    try {
      final decoded = jsonDecode(source);
      validateSessionSchema(decoded, checkSetup: checkSetup);
      _validateRecoveryShape(decoded);
    } on UnsupportedSessionFormatException {
      if (!_legacyUnreadableSeen) _legacyUnreadableNotice = true;
      _legacyUnreadableSeen = true;
      return false;
    } on UnsupportedCastlingSetupException {
      rethrow;
    } on FormatException {
      // Malformed legacy JSON is handled by the normal recovery path.
    }
    return true;
  }

  static Future<SessionRepository> get repository => _testRepository != null
      ? Future.value(_testRepository!)
      : _repository ??= () async {
          final path = await maiaEngineChannel.invokeMethod<String>(
            'dataDirectory',
          );
          if (path == null) {
            throw const FileSystemException('Session storage unavailable');
          }
          return SessionRepository(Directory('$path/sessions'));
        }();

  static Future<void> startNew({DateTime? gameStartedAt}) async {
    await _validateLegacyCheckpoint();
    await (await repository).startNew(gameStartedAt: gameStartedAt);
  }

  static Future<void> discardActive({bool keepArchive = false}) async {
    await _validateLegacyCheckpoint();
    await (await repository).discardActive(keepArchive: keepArchive);
  }

  static Future<List<RecentSession>> recent() async =>
      (await repository).recent();

  static Future<void> prepareHome() async {
    final store = await repository;
    await restoreOrMigrate(
      store,
      await SharedPreferences.getInstance(),
      forHome: true,
    );
    await store.prepareHome();
  }

  static Future<Map<String, dynamic>?> open(String id) async {
    final saved = await (await repository).open(id);
    return saved;
  }

  static Future<void> saveImportedAnnotations(
    String id,
    NativeTree tree,
  ) async => (await repository).saveImportedAnnotations(id, tree);

  static Future<void> delete(String id) async => (await repository).delete(id);
  static Future<void> deleteMany(Iterable<String> ids) async =>
      (await repository).deleteMany(ids);

  static Future<String?> readPgnForExport(String id) async =>
      (await repository).readPgnForExport(id);

  static Future<PgnImportResult> importCollection(
    PgnCollection collection, {
    void Function(PgnImportProgress)? onProgress,
  }) async =>
      (await repository).importCollection(collection, onProgress: onProgress);

  static Future<Map<String, dynamic>?> load() async =>
      restoreOrMigrate(await repository, await SharedPreferences.getInstance());

  /// If a process dies after writing the new file but before removing the old
  /// preference, the file (including a Home tombstone) remains authoritative.
  static Future<Map<String, dynamic>?> restoreOrMigrate(
    SessionRepository store,
    SharedPreferences preferences, {
    bool forHome = false,
  }) async {
    final legacyReadable = await _validateLegacyCheckpoint(
      preferences: preferences,
      checkSetup: false,
    );
    Map<String, dynamic>? saved;
    try {
      saved = forHome ? null : await store.load();
    } on UnsupportedCastlingSetupException catch (error) {
      if (error.recovered && legacyReadable) await preferences.remove(_key);
      rethrow;
    }
    validateSessionSchema(saved, checkSetup: !forHome);
    if (await store.hasCheckpoint()) {
      if (legacyReadable) await preferences.remove(_key);
      return saved;
    }
    if (!legacyReadable) return null;
    final legacy = preferences.getString(_key);
    if (legacy == null) return null;
    Map<String, dynamic> decoded;
    try {
      decoded = Map<String, dynamic>.from(jsonDecode(legacy) as Map);
      validateSessionSchema(decoded, checkSetup: false);
      if (decoded['schema'] != 1 && decoded['schema'] != 2) return null;
    } on UnsupportedCastlingSetupException {
      rethrow;
    } on UnsupportedSessionFormatException {
      rethrow;
    } catch (error, stack) {
      await AppDiagnostics.record('legacy-session-load', error, stack);
      return null;
    }
    try {
      if (forHome && GameHistory.gameData(decoded) == null) {
        // Analysis is memory-only; do not migrate an old Analysis checkpoint.
        await preferences.remove(_key);
        return null;
      }
      final converted = await store.migrateLegacyCheckpoint(
        decoded,
        convert: !forHome,
      );
      await preferences.remove(_key);
      return converted;
    } on SavedTreeConversionException catch (error) {
      if (error.recovered) await preferences.remove(_key);
      rethrow;
    } on UnsupportedCastlingSetupException catch (error) {
      if (error.recovered) await preferences.remove(_key);
      rethrow;
    }
  }

  static Future<void> save(Map<String, Object?> value) async {
    await _validateLegacyCheckpoint();
    await (await repository).save({'schema': 1, ...value});
  }

  /// A child analysis/game owns the checkpoint until its source is visible again.
  static Future<Future<void> Function()> preserveCheckpoint() async {
    await _validateLegacyCheckpoint();
    return (await repository).preserveCheckpoint();
  }

  static Future<void> clear() => startNew();
}
