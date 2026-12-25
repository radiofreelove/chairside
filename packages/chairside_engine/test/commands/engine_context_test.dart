import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:chairside_engine/src/cli/pipeline_setup.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/fake_pages.dart';
import '../support/repository.dart';

void main() {
  test('new story ids are random version 4 UUIDs in lowercase', () {
    final ids = {for (var i = 0; i < 200; i++) randomUuid()};
    expect(ids, hasLength(200));
    for (final id in ids) {
      expect(isLowercaseUuid(id), isTrue, reason: id);
      expect(id[14], '4');
      expect('89ab', contains(id[19]));
    }
  });

  group('PipelineSetup.use', () {
    EngineContext contextFor(PageFetcher Function() newPages) => EngineContext(
      root: Directory(repositoryRoot()),
      environment: const {},
      out: StringBuffer(),
      err: StringBuffer(),
      newClient: () => MockClient((_) async => http.Response('', 200)),
      newPages: newPages,
      wait: (_) async {},
      now: () => DateTime.utc(2027, 1, 15, 8, 20),
      elapsed: () => Duration.zero,
      newId: () => 'id-1',
    );

    test('closes the page fetcher after work completes', () async {
      final pages = FakePages((_) => fakePage('ok'));
      final code = await PipelineSetup.use(contextFor(() => pages), (
        setup,
      ) async {
        // Accessing integrity initializes the shared PageFetcher.
        expect(setup.integrity, isNotNull);
        expect(pages.isClosed, isFalse);
        return 0;
      });
      expect(code, 0);
      expect(pages.isClosed, isTrue);
    });

    test('closes the page fetcher even when work throws', () async {
      final pages = FakePages((_) => fakePage('ok'));
      await expectLater(
        PipelineSetup.use(contextFor(() => pages), (setup) async {
          expect(setup.integrity, isNotNull);
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );
      expect(pages.isClosed, isTrue);
    });

    test('does not open a page fetcher when work never uses it', () async {
      var opened = false;
      final code = await PipelineSetup.use(
        contextFor(() {
          opened = true;
          return FakePages((_) => fakePage('ok'));
        }),
        (_) async => 0,
      );
      expect(code, 0);
      expect(opened, isFalse);
    });
  });
}
