part of '../main.dart';

class SavedTreeConversionException implements Exception {
  const SavedTreeConversionException(this.cause);
  final Object cause;
  @override
  String toString() =>
      'Saved tree conversion failed; original data preserved: $cause';
}

/// One upstream tree and the actual recorded path. A takeback can leave editable
/// children beyond that path without turning those children into played moves.
class NativeTree {
  NativeTree(this.root, this.headers, this.comments, this.playedPath);
  final nt.Root root;
  final Map<String, String> headers;
  List<dc.PgnComment> comments;
  UciPath playedPath;

  factory NativeTree.fromPgn(String source) {
    if (utf8.encode(source).length > AnalysisSession.maxPgnBytes) {
      throw const FormatException('PGN is too large.');
    }
    AnalysisSession._validatePgnTokens(source);
    final game = dc.PgnGame.parsePgn(
      source,
      initHeaders: dc.PgnGame.emptyHeaders,
    );
    if (dc.Rule.fromPgn(game.headers['Variant']) != dc.Rule.chess) {
      throw const FormatException(
        'Only standard chess positions are supported.',
      );
    }
    AnalysisSession.validateFen(game.headers['FEN'] ?? dc.kInitialFEN);
    var count = 0, visited = 0;
    final pending = <dc.PgnNode<dc.PgnNodeData>>[game.moves];
    while (pending.isNotEmpty) {
      final node = pending.removeLast();
      count += node.children.length;
      if (count > 20000) throw const FormatException('PGN has too many moves.');
      pending.addAll(node.children);
    }
    final root = nt.Root.fromPgnGame(game, onVisitNode: (_, _, _) => visited++);
    if (count != visited) throw const FormatException('Illegal PGN move.');
    return NativeTree(
      root,
      {...game.headers, 'Result': game.headers['Result'] ?? '*'},
      game.comments.map(dc.PgnComment.fromPgn).toList(),
      root.mainlinePath,
    );
  }

  factory NativeTree.fromJson(Map value) {
    if (value['version'] != 1) {
      throw UnsupportedSessionFormatException('tree', value['version']);
    }
    final tree = NativeTree.fromPgn(value['pgn'] as String);
    final path = UciPath(value['playedPath'] as String);
    if (path.value.length.isOdd || tree.root.nodeAtOrNull(path) == null) {
      throw const FormatException('Invalid recorded path.');
    }
    tree.playedPath = path;
    return tree;
  }

  Map<String, Object> toJson() => {
    'version': 1,
    'pgn': export(),
    'playedPath': playedPath.value,
  };
  NativeTree copy() => NativeTree.fromJson(toJson());
  String export() => root.makePgn(headers.lock, comments.toIList()).trim();
  void recordLine(
    List<String> sans,
    List<Map<String, dynamic>> notes, {
    bool onlyNewAnnotations = false,
  }) {
    var path = UciPath.empty;
    for (var i = 0; i < sans.length; i++) {
      final move = root.nodeAt(path).position.parseSan(sans[i]);
      if (move == null) throw const FormatException('Illegal recorded move.');
      final inserted = root.addMoveAt(path, move);
      path = inserted.$1!;
      if (i < notes.length && (!onlyNewAnnotations || inserted.$2)) {
        applyNativeNote(root.branchAt(path)!, notes[i]);
      }
    }
    root.promoteAt(path, toMainline: true);
    playedPath = path;
  }

  UciPath pathForSan(Iterable<String> moves) {
    var path = UciPath.empty;
    for (final san in moves) {
      final child = root
          .nodeAt(path)
          .children
          .where((n) => n.sanMove.san == san)
          .firstOrNull;
      if (child == null) {
        throw const FormatException('Recorded move missing from tree.');
      }
      path += child.id;
    }
    return path;
  }

  /// PGN has no terminal RAV without a played sibling. The complete editable
  /// tree lives in native PGN; the source game's PGN keeps the played endpoint.
  String exportPlayed() {
    final tree = copy();
    tree.root.promoteAt(tree.playedPath, toMainline: true);
    tree.comments = tree.comments
        .where((c) => !(c.text?.startsWith('Unplayed takeback line') ?? false))
        .toList();
    final end = tree.root.nodeAt(tree.playedPath);
    if (end.children.isNotEmpty) {
      final tail = nt.Root(position: end.position)
        ..children.addAll(end.children);
      final text = tail
          .makePgn(
            {
              'Result': '*',
              if (end.position.fen != dc.kInitialFEN) ...{
                'SetUp': '1',
                'FEN': end.position.fen,
              },
            }.lock,
          )
          .replaceAll(RegExp(r'^\[.*\]\s*', multiLine: true), '')
          .replaceAll('{', '(')
          .replaceAll('}', ')')
          .trim();
      final label = playedPath.isEmpty
          ? 'Unplayed takeback line'
          : 'Unplayed takeback line after ply ${playedPath.size}';
      tree.comments = [...tree.comments, dc.PgnComment(text: '$label: $text')];
      end.children.clear();
    }
    return tree.export();
  }

  ReviewLine line(UciPath base, UciPath end) => ReviewLine(this, base, end);
  ReviewLine get mainline => line(UciPath.empty, playedPath);

  /// The old fixed panes consume line spans, derived from native node paths.
  /// These views own no moves, annotations, children, persistence, or mutations.
  List<ReviewLine> get lines => [
    mainline,
    for (final child in root.children)
      if (playedPath.isEmpty || child.id != playedPath.head)
        line(
          UciPath.empty,
          UciPath.join(UciPath.fromId(child.id), child.mainlinePath),
        ),
  ];
}

void applyNativeNote(nt.Branch node, Map note) {
  node.comments = (note['comments'] as List?)
      ?.cast<String>()
      .map(dc.PgnComment.fromPgn)
      .toList();
  node.startingComments = (note['startingComments'] as List?)
      ?.cast<String>()
      .map(dc.PgnComment.fromPgn)
      .toList();
  node.nags = (note['nags'] as List?)?.cast<int>();
}

class ReviewLine {
  ReviewLine(this.tree, this.base, this.end);
  final NativeTree tree;
  final UciPath base, end;
  int get basePly => base.size;
  String get baseFen => tree.root.nodeAt(base).position.fen;
  late final List<nt.Branch> branches = tree.root
      .branchesOn(end)
      .skip(base.size)
      .toList();
  late final List<String> sanMoves = branches
      .map((n) => n.sanMove.san)
      .toList();
  List<Map<String, dynamic>> get annotations => branches
      .map(
        (n) => <String, dynamic>{
          if (n.comments != null)
            'comments': n.comments!.map((c) => c.makeComment()).toList(),
          if (n.startingComments != null)
            'startingComments': n.startingComments!
                .map((c) => c.makeComment())
                .toList(),
          if (n.nags != null) 'nags': n.nags,
        },
      )
      .toList();
  UciPath pathAt(int index) => end.truncate(base.size + index);
  List<ReviewLine> get children {
    final result = <ReviewLine>[];
    for (var offset = 1; offset <= branches.length; offset++) {
      final path = pathAt(offset);
      final next = offset < branches.length ? end[path.size] : null;
      for (final child in tree.root.nodeAt(path).children) {
        if (child.id == next) continue;
        var childEnd = path + child.id;
        childEnd = UciPath.join(childEnd, child.mainlinePath);
        result.add(tree.line(path, childEnd));
      }
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      other is ReviewLine &&
      identical(tree, other.tree) &&
      base == other.base &&
      end == other.end;
  @override
  int get hashCode => Object.hash(identityHashCode(tree), base, end);
}

/// Owner-approved A (#77/#317, December 2, 2026): consume old descriptors once,
/// directly into native nodes. This is a reader, never an alternate tree model.
NativeTree readSessionTree(Map data, String pgn) {
  if (data['tree'] case final Map native) return NativeTree.fromJson(native);
  final tree = NativeTree.fromPgn(pgn);
  final pgnNodes = <nt.Node>{};
  tree.root.updateAll(pgnNodes.add);
  final descriptors = data['variations'] as List? ?? const [];
  var count = 0;
  void recover(Map descriptor, UciPath context, int depth) {
    if (depth > 64) throw const FormatException('Saved tree is too deep.');
    final ply = descriptor['basePly'] as int;
    final fen = descriptor['baseFen'] as String;
    AnalysisSession.validateFen(fen);
    // Resolve on the recorded/parent line. A top-level descriptor beyond its
    // endpoint needs one unique recovered parent; transpositions never guess.
    var base = context.truncate(ply);
    if (depth == 0 && ply > context.size) {
      final matches = <UciPath>[];
      final pending = <UciPath>[UciPath.empty];
      while (pending.isNotEmpty) {
        final candidate = pending.removeLast();
        final node = tree.root.nodeAt(candidate);
        if (candidate.size == ply) {
          if (sameChessPosition(node.position.fen, fen)) matches.add(candidate);
        } else {
          pending.addAll(node.children.map((child) => candidate + child.id));
        }
      }
      if (matches.length != 1) {
        throw const FormatException('Ambiguous saved variation parent.');
      }
      base = matches.single;
    }
    if (base.size != ply ||
        !sameChessPosition(tree.root.nodeAt(base).position.fen, fen)) {
      throw const FormatException('Ambiguous saved variation parent.');
    }
    var path = base;
    final sans = (descriptor['sanMoves'] as List).cast<String>();
    final notes = descriptor['annotations'] as List? ?? const [];
    for (var i = 0; i < sans.length; i++) {
      if (++count > 20000) {
        throw const FormatException('Saved tree has too many moves.');
      }
      final parent = tree.root.nodeAt(path);
      final move = parent.position.parseSan(sans[i]);
      if (move == null) {
        throw const FormatException('Illegal saved variation move.');
      }
      final added = tree.root.addMoveAt(path, move);
      path = added.$1!;
      // Native PGN is authoritative. Only recovered nodes receive JSON notes.
      if (i < notes.length) {
        final node = tree.root.branchAt(path)!;
        if (!pgnNodes.contains(node)) {
          final noteNode = nt.Branch(
            position: node.position,
            sanMove: node.sanMove,
          );
          applyNativeNote(noteNode, notes[i] as Map);
          if (node.nags != null && noteNode.nags != null) {
            noteNode.nags = {...node.nags!, ...noteNode.nags!}.toList();
          }
          node.merge(noteNode);
        }
      }
    }
    for (final child in descriptor['children'] as List? ?? const []) {
      recover(child as Map, path, depth + 1);
    }
  }

  for (final descriptor in descriptors) {
    recover(descriptor as Map, tree.playedPath, 0);
  }
  return NativeTree.fromJson(tree.toJson());
}

bool sameChessPosition(String left, String right) {
  if (left == right) return true;
  try {
    return dc.Chess.fromSetup(dc.Setup.parseFen(left)).fen ==
        dc.Chess.fromSetup(dc.Setup.parseFen(right)).fen;
  } on Exception {
    return false;
  }
}

/// Returns the original object when no legacy descriptors remain. The caller
/// commits a changed payload atomically only after every nested tree converts.
Map<String, dynamic> convertLegacySessionTrees(Map<String, dynamic> data) {
  validateSessionSchema(data);
  var result = data;
  for (final key in ['activeGame', 'game']) {
    if (data[key] case final Map activeGame) {
      final converted = convertLegacySessionTrees(
        Map<String, dynamic>.from(activeGame),
      );
      if (!identical(converted, activeGame) &&
          !mapEquals(converted, activeGame)) {
        result = {...result, key: converted};
      }
    }
  }
  if (['game', 'review', 'analysis'].contains(data['type']) &&
      data.containsKey('variations')) {
    final session = data['session'];
    final pgn = data['pgn'] ?? (session is Map ? session['pgn'] : null);
    if (pgn is! String) {
      throw const FormatException('Saved tree has no source PGN.');
    }
    final tree = readSessionTree(data, pgn);
    result =
        {
            ...result,
            'tree': tree.toJson(),
            if (data['type'] == 'game') 'pgn': tree.exportPlayed(),
          }
          ..remove('variations')
          ..remove('treeIsAuthoritative');
  }
  if (result['tree'] is Map ||
      (result['activeGame'] as Map?)?['schema'] == 2 ||
      (result['game'] as Map?)?['schema'] == 2) {
    result = {
      ...result,
      'schema': 2,
      if (result['type'] == 'endgame-drill') 'version': 3,
    };
  }
  return result;
}

Map<String, dynamic> safelyConvertLegacySessionTrees(
  Map<String, dynamic> data,
) {
  try {
    return convertLegacySessionTrees(data);
  } on UnsupportedSessionFormatException {
    rethrow;
  } catch (error) {
    throw SavedTreeConversionException(error);
  }
}
