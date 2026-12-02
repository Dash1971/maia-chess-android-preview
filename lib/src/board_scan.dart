part of '../main.dart';

/// Android owns the scoped source file; Dart receives only a small JPEG preview.
class BoardScanImage {
  const BoardScanImage(this.token, this.preview, {this.preparationMs});
  final String token;
  final Uint8List preview;
  final int? preparationMs;
}

enum BoardScanStage {
  preparingPhoto('preparing_photo'),
  loadingScanner('loading_scanner'),
  findingBoard('finding_board'),
  preparingBoard('preparing_board'),
  readingPieces('reading_pieces');

  const BoardScanStage(this.wireName);
  final String wireName;

  String label(AppLocalizations strings) => switch (this) {
    preparingPhoto => strings.scanPreparingPhoto,
    loadingScanner => strings.scanLoadingScanner,
    findingBoard => strings.scanFindingBoard,
    preparingBoard => strings.scanPreparingBoard,
    readingPieces => strings.scanReadingPieces,
  };
}

class BoardScanProgress {
  const BoardScanProgress(this.stage, this.elapsedMs);
  final BoardScanStage stage;
  final int elapsedMs;

  static BoardScanProgress? parse(Object? value) {
    if (value is! Map) return null;
    final elapsed = _scanMilliseconds(value['durationMs']);
    if (elapsed == null) return null;
    for (final stage in BoardScanStage.values) {
      if (value['stage'] == stage.wireName) {
        return BoardScanProgress(stage, elapsed);
      }
    }
    return null;
  }
}

int? _scanMilliseconds(Object? value) =>
    value is int && value >= 0 && value <= 604800000 ? value : null;

String _scanErrorCode(String code) =>
    const [
      'scan_no_board',
      'scan_too_large',
      'scan_read_failed',
      'scan_stale',
      'scan_busy',
      'scan_picker_unavailable',
    ].contains(code)
    ? code
    : 'platform';

// Explicit allowlists keep arbitrary platform errors, image tokens, FEN and
// metadata out of the existing bounded, local diagnostics log.
String _scanDiagnostics(Object? value) {
  if (value is! Map) return '';
  final fields = <String>[];
  final progress = BoardScanProgress.parse(value);
  if (progress != null) {
    fields.add('stage=${progress.stage.wireName}');
    fields.add('nativeMs=${progress.elapsedMs}');
  }
  if (const [
    'none',
    'memory',
    'native',
    'input',
    'other',
  ].contains(value['failure'])) {
    fields.add('failure=${value['failure']}');
  }
  final timings = value['timings'];
  if (timings is Map) {
    for (final stage in BoardScanStage.values) {
      final ms = _scanMilliseconds(timings[stage.wireName]);
      if (ms != null) fields.add('${stage.wireName}Ms=$ms');
    }
  }
  return fields.join(' ');
}

class BoardScanner {
  const BoardScanner();

  Future<BoardScanImage?> pick({required bool camera}) async {
    final Map<String, dynamic>? value;
    try {
      value = await maiaEngineChannel.invokeMapMethod<String, dynamic>(
        'pickBoardScanImage',
        {'camera': camera},
      );
    } on PlatformException catch (error) {
      unawaited(
        AppDiagnostics.recordEvent(
          'board-scan-image-failed code=${_scanErrorCode(error.code)}',
        ),
      );
      rethrow;
    } on MissingPluginException {
      unawaited(
        AppDiagnostics.recordEvent('board-scan-image-failed code=unavailable'),
      );
      rethrow;
    }
    if (value == null) return null;
    final token = value['token'];
    final preview = value['preview'];
    if (token is! String ||
        preview is! Uint8List ||
        preview.length > 512 * 1024) {
      unawaited(
        AppDiagnostics.recordEvent(
          'board-scan-image-failed code=invalid_response',
        ),
      );
      throw const FormatException('Invalid scanner image response');
    }
    return BoardScanImage(
      token,
      preview,
      preparationMs: _scanMilliseconds(value['preparationMs']),
    );
  }

  Future<String> recognize(
    BoardScanImage image, {
    ValueChanged<BoardScanProgress>? onProgress,
  }) async {
    final timer = Stopwatch()..start();
    var active = true, polling = false;
    var stage = BoardScanStage.preparingPhoto;
    var elapsed = 0;
    Object? diagnostics;
    var outcome = 'failed';
    var code = 'other';
    unawaited(AppDiagnostics.recordEvent('board-scan-start'));
    final poller = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      if (!active || polling) return;
      polling = true;
      try {
        final value = await maiaEngineChannel.invokeMethod<Object?>(
          'boardScanProgress',
          {'token': image.token},
        );
        if (!active) return;
        final next = BoardScanProgress.parse(value);
        if (next == null ||
            next.stage.index < stage.index ||
            next.elapsedMs < elapsed) {
          return;
        }
        if (stage != next.stage) {
          stage = next.stage;
          unawaited(
            AppDiagnostics.recordEvent(
              'board-scan-stage stage=${stage.wireName}',
            ),
          );
        }
        elapsed = next.elapsedMs;
        onProgress?.call(next);
      } catch (_) {
        // Missing/failed progress reporting must never fail recognition.
      } finally {
        polling = false;
      }
    });
    try {
      final value = await maiaEngineChannel.invokeMapMethod<String, dynamic>(
        'recognizeBoardScanImage',
        {'token': image.token},
      );
      diagnostics = value?['diagnostics'];
      final placement = value?['placement'];
      if (placement is! String || placement.contains(' ')) {
        throw const FormatException('Invalid scanner placement');
      }
      // Parse as an editable draft, permitting missing/extra kings for correction.
      BoardEditorDraft('$placement w - - 0 1');
      outcome = 'success';
      code = 'none';
      return placement;
    } on PlatformException catch (error) {
      diagnostics = error.details;
      code = _scanErrorCode(error.code);
      rethrow;
    } on FormatException {
      code = 'invalid_response';
      rethrow;
    } finally {
      active = false;
      poller.cancel();
      timer.stop();
      final preparation = _scanMilliseconds(image.preparationMs);
      unawaited(
        AppDiagnostics.recordEvent(
          'board-scan-complete outcome=$outcome code=$code durationMs=${timer.elapsedMilliseconds}'
          '${preparation == null ? '' : ' previewMs=$preparation'} '
          '${_scanDiagnostics(diagnostics)}',
        ),
      );
    }
  }

  Future<void> discard(BoardScanImage image) async {
    try {
      await maiaEngineChannel.invokeMethod<void>('discardBoardScanImage', {
        'token': image.token,
      });
    } on PlatformException {
      // Native finally/next startup also removes task-owned images.
    } on MissingPluginException {
      // A disposed platform engine has no image left for this Dart screen.
    }
  }
}
