part of '../main.dart';

/// Concrete route/dialog/render callbacks. Game state stays in GameController.
typedef GamePresentation = ({
  bool Function() canRun,
  bool Function() foreground,
  bool Function() routeVisible,
  bool Function() boardDialogOpen,
  Future<String?> Function(List<BoardCandidate>) chooseBoard,
  Future<String?> Function(List<String>) chooseMove,
  Future<String?> Function(String, String?) confirmMotor,
  VoidCallback cancelBoardDialog,
  VoidCallback disarmReset,
  void Function({bool preservePremoves}) pauseGame,
  void Function({bool requestEngineMove}) resumeGame,
  void Function({bool animate, bool resetPremove}) syncBoard,
  Future<bool?> Function({bool force, bool requestEngineOnResume}) promptClaim,
  Future<void> Function(String, {bool fromChessnut}) commitHuman,
  Future<void> Function() playMaia,
  Future<void> Function() playInApp,
  void Function({bool playFeedback}) conclusion,
  void Function(String) newGameFromBoard,
});
