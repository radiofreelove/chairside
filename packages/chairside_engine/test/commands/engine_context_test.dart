import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:chairside_engine/src/cli/pipeline_setup.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fake_d1.dart';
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

  group('PipelineSetup.prepareDatabase', () {
    test('batches all sorted migration files into one D1 request', () async {
      final root = copyOfRepository(['migrations']);
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/migrations/0003_extra.sql').writeAsStringSync(
        '-- extra migration\n'
        'CREATE INDEX IF NOT EXISTS idx_extra_runs '
        'ON pipeline_runs (status);\n',
      );

      final database = FakeD1(schema: false);
      addTearDown(database.close);

      final context = EngineContext(
        root: root,
        environment: const {
          'CLOUDFLARE_ACCOUNT_ID': testAccount,
          'CLOUDFLARE_API_TOKEN': testToken,
          'CLOUDFLARE_D1_DATABASE_ID': testDatabase,
        },
        out: StringBuffer(),
        err: StringBuffer(),
        newClient: () => MockClient(database.answer),
        newPages: () => FakePages((_) => fakePage('ok')),
        wait: (_) async {},
        now: () => DateTime.utc(2027, 1, 15, 8, 20),
        elapsed: () => Duration.zero,
        newId: () => 'id-1',
      );

      await PipelineSetup.use(context, (setup) async {
        await setup.prepareDatabase();
        return 0;
      });

      expect(database.requests, 1);
      expect([
        for (final row in database.rows(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name NOT LIKE 'sqlite_%' ORDER BY name",
        ))
          row['name'],
      ], containsAll(['idx_pipeline_runs_job_started', 'idx_extra_runs']));
      final createTableIndex = database.statements.indexWhere(
        (sql) => sql.contains('CREATE TABLE IF NOT EXISTS pipeline_runs'),
      );
      final perfIndex = database.statements.indexWhere(
        (sql) => sql.contains('idx_pipeline_runs_job_started'),
      );
      final extraIndex = database.statements.indexWhere(
        (sql) => sql.contains('idx_extra_runs'),
      );
      expect(createTableIndex, greaterThanOrEqualTo(0));
      expect(perfIndex, greaterThan(createTableIndex));
      expect(extraIndex, greaterThan(perfIndex));
    });
  });

  group('findRepositoryRoot', () {
    test('finds the repository root from a nested folder', () {
      final nested = Directory(
        p.join(repositoryRoot(), 'packages', 'chairside_engine', 'lib'),
      );
      expect(findRepositoryRoot(nested).path, repositoryRoot());
    });

    test('returns the starting folder when outside a repository', () {
      final outside = Directory.systemTemp.createTempSync('chairside-outside-');
      addTearDown(() => outside.deleteSync(recursive: true));
      expect(findRepositoryRoot(outside).path, outside.absolute.path);
    });
  });
}
