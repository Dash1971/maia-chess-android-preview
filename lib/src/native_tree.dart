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
    return NativeTree._fromParsedPgn(game);
  }

  factory NativeTree._fromParsedPgn(dc.PgnGame<dc.PgnNodeData> game) {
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
    'playedPath': canonicalPath(playedPath).value,
  };
  // PGN reparsing assigns duplicate-move IDs in sibling order. Promotion and
  // deletion retain live IDs, so serialize the equivalent canonical path.
  UciPath canonicalPath(UciPath path) {
    if (path.value.length.isOdd) {
      throw const FormatException('Invalid recorded path.');
    }
    var result = UciPath.empty;
    nt.Node parent = root;
    for (final branch in root.branchesOn(path)) {
      final index = parent.children.indexOf(branch);
      final base = branch.id.basePair;
      final duplicate = parent.children
          .take(index)
          .where((sibling) => sibling.id.basePair == base)
          .length;
      result += UciCharPair.disambiguated(base, duplicate);
      parent = branch;
    }
    if (result.size != path.size) {
      throw const FormatException('Invalid recorded path.');
    }
    return result;
  }

  UciPath? readPath(Object? value) {
    if (value == null) return null;
    if (value is! String ||
        value.length.isOdd ||
        root.nodeAtOrNull(UciPath(value)) == null) {
      throw const FormatException('Invalid selected path.');
    }
    return UciPath(value);
  }

  NativeTree copy() {
    final clone = NativeTree.fromPgn(export());
    final pending = <(nt.Node, nt.Node)>[(root, clone.root)];
    while (pending.isNotEmpty) {
      final (from, to) = pending.removeLast();
      for (var i = 0; i < from.children.length; i++) {
        to.children[i].id = from.children[i].id;
        pending.add((from.children[i], to.children[i]));
      }
    }
    clone.playedPath = clone.readPath(playedPath.value)!;
    return clone;
  }

  /// Restore only the actual source suffix deleted in Review, leaving unrelated
  /// deleted alternatives absent. Existing exact-context annotations remain.
  void restorePlayedLine(NativeTree source, UciPath anchor) {
    if (anchor.size > source.playedPath.size ||
        !sameChessPosition(
          root.nodeAt(anchor).position.fen,
          source.root
              .nodeAt(source.playedPath.truncate(anchor.size))
              .position
              .fen,
        )) {
      throw const FormatException('Invalid source path.');
    }
    var path = anchor;
    if (anchor.size < source.playedPath.size) {
      final snapshot = source.copy();
      final suffix = snapshot.root
          .branchesOn(snapshot.playedPath)
          .skip(anchor.size)
          .toList();
      for (var i = 0; i < suffix.length; i++) {
        suffix[i].children
          ..clear()
          ..addAll(i + 1 < suffix.length ? [suffix[i + 1]] : []);
      }
      root.nodeAt(anchor).addChild(suffix.first);
      for (final branch in suffix) {
        path += branch.id;
      }
    }
    root.promoteAt(path, toMainline: true);
    playedPath = path;
  }

  UciPath uniqueSourceAnchor(Iterable<String> sans) {
    var path = UciPath.empty;
    for (final san in sans) {
      final children = root
          .nodeAt(path)
          .children
          .where((node) => node.sanMove.san == san)
          .toList();
      if (children.length != 1) break;
      path += children.single.id;
    }
    return path;
  }

  String export() => root.makePgn(headers.lock, comments.toIList()).trim();
  void recordLine(List<String> sans, List<Map<String, dynamic>> notes) {
    var path = UciPath.empty;
    for (var i = 0; i < sans.length; i++) {
      final move = root.nodeAt(path).position.parseSan(sans[i]);
      if (move == null) throw const FormatException('Illegal recorded move.');
      final inserted = root.addMoveAt(path, move);
      path = inserted.$1!;
      if (i < notes.length) {
        applyNativeNote(root.branchAt(path)!, notes[i]);
      }
    }
    root.promoteAt(path, toMainline: true);
    playedPath = path;
  }

  /// PGN has no terminal RAV without a played sibling. The complete editable
  /// tree lives in native PGN; the source game's PGN keeps the played endpoint.
  String exportPlayed() {
    final tree = copy();
    tree.root.promoteAt(tree.playedPath, toMainline: true);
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
      final generated = '$label: $text';
      if (!tree.comments.any((comment) => comment.makeComment() == generated)) {
        tree.comments.add(dc.PgnComment(text: generated));
      }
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
    final line = branches;
    for (var index = 0; index < line.length; index++) {
      final next = index + 1 < line.length ? line[index + 1].id : null;
      for (final child in line[index].children) {
        if (child.id == next) continue;
        final path = pathAt(index + 1);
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
      if (i < notes.length) {
        final node = tree.root.branchAt(path)!;
        final noteNode = nt.Branch(
          position: node.position,
          sanMove: node.sanMove,
        );
        applyNativeNote(noteNode, notes[i] as Map);
        if (pgnNodes.contains(node)) {
          // Recorded evals, quality grades and clocks supersede stale JSON.
          // Human prose, diagrams, unknown commands and general NAGs do not.
          dc.PgnComment human(dc.PgnComment comment) => dc.PgnComment(
            text: comment.text,
            shapes: comment.shapes,
            commands: comment.commands,
          );
          List<dc.PgnComment>? missing(
            List<dc.PgnComment>? notes,
            List<dc.PgnComment>? recorded,
          ) => notes
              ?.map(human)
              .where(
                (note) =>
                    note.makeComment().isNotEmpty &&
                    !(recorded ?? const <dc.PgnComment>[]).any(
                      (existing) =>
                          human(existing).makeComment() == note.makeComment(),
                    ),
              )
              .toList();
          noteNode.comments = missing(noteNode.comments, node.comments);
          noteNode.startingComments = missing(
            noteNode.startingComments,
            node.startingComments,
          );
          noteNode.nags = noteNode.nags
              ?.where((nag) => nag < 1 || nag > 6)
              .toList();
        }
        noteNode.nags = {...?node.nags, ...?noteNode.nags}.toList();
        node.merge(noteNode);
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
