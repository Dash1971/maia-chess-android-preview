part of '../main.dart';

/// Concrete route/dialog/render callbacks. Game state stays in GameController.
typedef GamePresentation = ({
  bool Function() canRun,
  bool Function() viewingLive,
  dc.NormalMove? Function() takePremove,
  VoidCallback clearPremove,
  VoidCallback acceptedMoveFeedback,
  VoidCallback invalidMoveFeedback,
  VoidCallback cancelFeedback,
  VoidCallback updateBoard,
  bool Function() foreground,
  bool Function() routeVisible,
  bool Function() boardDialogOpen,
  Future<String?> Function(List<BoardCandidate>) chooseBoard,
  Future<String?> Function(List<String>) chooseMove,
  Future<String?> Function(String, String?) confirmMotor,
  VoidCallback cancelBoardDialog,
  void Function(_PlayMessage) showMessage,
  VoidCallback cancelClaim,
  VoidCallback resetGameView,
  VoidCallback promptRestoredClaim,
  VoidCallback disarmReset,
  void Function({bool animate, bool resetPremove}) syncBoard,
  Future<bool?> Function({bool force, bool requestEngineOnResume}) promptClaim,
  void Function({bool playFeedback}) conclusion,
  void Function(String) newGameFromBoard,
});
