import 'package:maia_chess/main.dart';

NativeTree savedGameTree(Map record) =>
    readSessionTree(record, record['pgn'] as String);

List<String> savedGameMoves(Map record) =>
    savedGameTree(record).uciMoves.toList();

List<String> savedGamePositions(Map record) =>
    savedGameTree(record).playedNodes.map((node) => node.position.fen).toList();
