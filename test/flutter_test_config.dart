import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'fixtures/session_storage.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final storage = SessionStorageIo();
  await IOOverrides.runWithIOOverrides(() async {
    setUp(storage.reset);
    await testMain();
  }, storage);
}
