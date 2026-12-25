import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';
import '../support/fake_services.dart';
import '../support/repository.dart';
import '../support/sample_stories.dart';
import '../support/stored_editions.dart';

void main() {
  final now = DateTime.utc(2027, 1, 15, 8, 25);
  final edition = Edition(
    editionDate: CalendarDate.parse('2027-01-15'),
    publishedAt: now,
    stories: [inventedStory(1)],
    retractedIds: const [],
  );
  final headers = File('${repositoryRoot()}/edge/edition_headers')
      .readAsStringSync();

  late FakeServices services;
  late StoryStore stories;
  late List<Duration> waits;
  late Ed25519Signer signer;
  late Map<String, Uint8List> trustedKeys;
  setUp(() async {
    services = FakeServices();
    stories = StoryStore(services.database.client());
    waits = [];
    signer = await sampleEditionSigner();
    trustedKeys = {'2027-02': signer.publicKey};
  });
  tearDown(() => services.database.close());

  EditionPublisher publisher() => EditionPublisher(
    signer: signer,
    trustedKeys: trustedKeys,
    headers: headers,
    upload: DirectUpload(
      accountId: testAccount,
      apiToken: testToken,
      client: MockClient(services.answer),
      wait: (_) async {},
    ),
    client: MockClient(services.answer),
    stories: stories,
    now: () => now,
    wait: (duration) async => waits.add(duration),
  );

  Future<void> publish(Edition edition) => publisher().publish(edition);

  test('publishes a signed file that readers can verify', () async {
    await publish(edition);
    final verified = await verifyAndParseEdition(
      services.liveEdition!,
      trustedKeys,
      now: now,
    );
    expect(verified.edition.toJson(), edition.toJson());
    expect(verified.envelope.keyId, '2027-02');
    expect(services.liveHeaders, headers);
    expect((await stories.latestEdition())!.toJson(), edition.toJson());
    expect(waits, isEmpty);
  });

  test('a key that readers do not trust signs nothing', () async {
    trustedKeys = {
      '2027-01': (await Ed25519Signer.fromSeed(
        utf8.encode('another key for this test only.!'),
      )).publicKey,
    };
    expect(publisher, throwsA(isA<UntrustedKeyException>()));
    expect(services.requests, isEmpty);
  });

  test('waits until readers get the new file', () async {
    services
      ..liveEdition = utf8.encode('{"old": true}')
      ..staleReads = 3;
    await publish(edition);
    expect(waits, List.filled(3, const Duration(seconds: 5)));
    expect(await stories.latestEdition(), isNotNull);
  });

  test('gives up after ten looks, but knows what it sent', () async {
    services
      ..liveEdition = utf8.encode('{"old": true}')
      ..staleReads = 100;
    await expectLater(publish(edition), throwsA(isA<ReadBackException>()));
    expect(
      services.requests.where((it) => it.url.host == 'readchairside.com'),
      hasLength(10),
    );
    expect(waits, hasLength(9));
    expect(
      (await stories.latestEdition())!.toJson(),
      edition.toJson(),
      reason: 'readers may get it a minute later',
    );
  });

  test('uploads nothing that the database does not know', () async {
    services.database.isDown = true;
    await expectLater(publish(edition), throwsA(isA<CloudflareException>()));
    expect(
      services.requests.where((it) => it.url.path != FakeD1.path),
      isEmpty,
    );
    expect(services.liveEdition, isNull);
  });

  test('never asks a cache for the file', () async {
    await publish(edition);
    final look = services.requests.lastWhere(
      (it) => it.url.host == 'readchairside.com',
    );
    expect('${look.url}', AppLinks.editionUrl);
    expect(look.headers['cache-control'], 'no-cache');
    expect(look.headers, isNot(contains('authorization')));
  });

  test('a refused upload leaves the live edition alone', () async {
    services
      ..liveEdition = utf8.encode('{"old": true}')
      ..refusesUploads = true;
    await expectLater(publish(edition), throwsA(isA<DeployException>()));
    expect(utf8.decode(services.liveEdition!), '{"old": true}');
  });

  group('bringing the live edition up to date', () {
    test('needs an edition', () async {
      expect(await publisher().refresh(), isFalse);
      expect(services.liveEdition, isNull);
    });

    test('changes nothing when readers have it', () async {
      await publish(edition);
      final live = services.liveEdition;
      expect(await publisher().refresh(), isFalse);
      expect(services.liveEdition, same(live));
    });

    test('changes nothing when readers got it a little later', () async {
      services.staleReads = 10;
      await expectLater(publish(edition), throwsA(isA<ReadBackException>()));
      final live = services.liveEdition;
      expect(await publisher().refresh(), isFalse);
      expect(services.liveEdition, same(live));
    });

    test('sends an edition again that readers did not get', () async {
      services
        ..liveEdition = utf8.encode('{"old": true}')
        ..refusesUploads = true;
      await expectLater(publish(edition), throwsA(isA<DeployException>()));

      services.refusesUploads = false;
      expect(await publisher().refresh(), isTrue);
      final live = (await verifyAndParseEdition(
        services.liveEdition!,
        trustedKeys,
        now: now,
      )).edition;
      expect(live.stories, edition.stories);
      expect(live.editionDate, edition.editionDate);
      expect(await publisher().refresh(), isFalse);
    });

    test('looks three times before it sends an edition again', () async {
      await publish(edition);
      final live = services.liveEdition;
      waits.clear();
      var looks = 0;
      services.onLook = () => services.isSiteDown = ++looks < 3;
      expect(await publisher().refresh(), isFalse);
      expect(waits, hasLength(2));
      expect(services.liveEdition, same(live));
    });

    test('takes a retracted story out and keeps the date', () async {
      await publishStored(services.database, edition, keyId: '2027-02');
      await stories.retract(
        (await stories.byId(storyId(1)))!,
        RetractionStatus.retracted,
        note: 'The journal retracted the paper.',
        now: now,
      );
      expect(await publisher().refresh(), isTrue);
      final live = (await verifyAndParseEdition(
        services.liveEdition!,
        trustedKeys,
        now: now,
      )).edition;
      expect(live.stories, isEmpty);
      expect(live.retractedIds, [storyId(1)]);
      expect(live.editionDate, edition.editionDate);
      expect(
        live.publishedAt,
        now.add(const Duration(seconds: 1)),
        reason: 'an app takes only a newer file',
      );
      expect(await publisher().refresh(), isFalse);
    });

    test('signs the same stories again after a change of the key', () async {
      await publishStored(services.database, edition, keyId: '2027-01');
      expect(await publisher().refresh(), isTrue);
      final live = await verifyAndParseEdition(
        services.liveEdition!,
        trustedKeys,
        now: now,
      );
      expect(live.envelope.keyId, '2027-02');
      expect(live.edition.stories, edition.stories);
      expect(live.edition.publishedAt, now.add(const Duration(seconds: 1)));
      expect(await publisher().refresh(), isFalse);
    });

    test(
      'reads editions once during refresh and zero times when latest is passed',
      () async {
        await publish(edition);
        services.database.statements.clear();

        expect(await publisher().refresh(), isFalse);
        final editionReads = services.database.statements.where(
          (sql) => sql.startsWith(
            'SELECT payload_sha256, envelope_json FROM editions',
          ),
        );
        expect(editionReads, hasLength(1));

        final latest = (await stories.latest())!;
        services.database.statements.clear();

        expect(await publisher().hasArrived(latest: latest), isTrue);
        expect(await publisher().refresh(latest: latest), isFalse);
        expect(
          services.database.statements.where(
            (sql) => sql.startsWith(
              'SELECT payload_sha256, envelope_json FROM editions',
            ),
          ),
          isEmpty,
        );
      },
    );

    test(
      'reuses precomputed revised edition and arrived flag without repeating '
      'queries or polls',
      () async {
        await publish(edition);
        final latest = (await stories.latest())!;
        final revised = await stories.revise(latest.edition);
        final live = services.liveEdition;

        services.database.statements.clear();
        services.requests.clear();
        waits.clear();
        expect(
          await publisher().refresh(
            latest: latest,
            revised: revised,
            arrived: true,
          ),
          isFalse,
        );
        expect(services.database.statements, isEmpty);
        expect(
          services.requests.where((it) => it.url.host == 'readchairside.com'),
          isEmpty,
        );
        expect(services.liveEdition, same(live));

        // Passing only revised still checks arrival once, with zero revise SQL.
        services.database.statements.clear();
        services.requests.clear();
        expect(
          await publisher().refresh(latest: latest, revised: revised),
          isFalse,
        );
        expect(services.database.statements, isEmpty);
        expect(
          services.requests.where((it) => it.url.host == 'readchairside.com'),
          hasLength(1),
        );

        // Passing only arrived: true runs revise once, with zero live GETs.
        services.database.statements.clear();
        services.requests.clear();
        expect(
          await publisher().refresh(latest: latest, arrived: true),
          isFalse,
        );
        expect(
          services.database.statements.where(
            (sql) => sql.startsWith('SELECT p.story_id FROM published_stories'),
          ),
          hasLength(1),
        );
        expect(
          services.requests.where((it) => it.url.host == 'readchairside.com'),
          isEmpty,
        );

        // Passing arrived: false republishes without re-polling before upload.
        services.database.statements.clear();
        services.requests.clear();
        waits.clear();
        expect(
          await publisher().refresh(
            latest: latest,
            revised: revised,
            arrived: false,
          ),
          isTrue,
        );
        expect(
          services.database.statements.where(
            (sql) => sql.startsWith('SELECT p.story_id FROM published_stories'),
          ),
          isEmpty,
        );
        expect(
          services.requests.where((it) => it.url.host == 'readchairside.com'),
          hasLength(1),
          reason: 'only the post-upload readback GET should run',
        );
        expect(waits, isEmpty);
      },
    );
  });

  test('never uploads an edition that readers would refuse', () async {
    final tooEarly = Edition(
      editionDate: CalendarDate.parse('2027-01-20'),
      publishedAt: DateTime.utc(2027, 1, 20),
      stories: const [],
      retractedIds: const [],
    );
    await expectLater(
      publish(tooEarly),
      throwsA(isA<EditionVerificationException>()),
    );
    expect(services.requests, isEmpty);
  });
}
