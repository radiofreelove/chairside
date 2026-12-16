// The publish job: re-checks, signing, confirmation and every way it stops.
// Signing uses the OpenSSL command line, as the workflow does.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

import 'support/fake_net.dart';
import 'support/nightly_fixtures.dart';
import 'support/publish_fixtures.dart';

final _today = CalendarDate(2026, 12, 15);
final _now = DateTime.utc(2026, 12, 15, 13, 7, 42, 512);

QueuedEdition _queued(List<int> stories, {CalendarDate? date}) => QueuedEdition(
  date: date ?? _today,
  storyIds: [for (final n in stories) uuid(n)],
);

void main() {
  final sources = realSources();
  late TestKey key;

  setUpAll(() async => key = await TestKey.create());
  tearDownAll(() async => key.delete());

  PublishJob job(FakePublishDesk desk, {Map<String, String>? keys}) =>
      PublishJob(
        desk: desk,
        sources: sources,
        keys: keys ?? key.keys,
        now: () => _now,
        sleep: (_) async {},
      );

  group('prepare', () {
    test('does nothing when no edition is queued', () async {
      final desk = FakePublishDesk();
      expect(await job(desk).prepare(OpenSslSigner(key.path)), isNull);
      expect(desk.runs, isEmpty);
      expect(desk.claimed, isEmpty);
    });

    test('claims, checks, signs and verifies the queued edition', () async {
      final desk = FakePublishDesk(
        queued: [
          _queued([2, 1]),
        ],
        stories: [goodStory(1), goodStory(2)],
        retracted: [uuid(9)],
      );
      final prepared = await job(desk).prepare(OpenSslSigner(key.path));
      expect(prepared, isNotNull);
      expect(desk.claimed, [_today]);
      expect(desk.failed, isEmpty);
      expect(desk.runs.keys, [1]);
      expect(desk.runs[1], isNull, reason: 'the run finishes at confirm');
      expect(desk.retractedSinceAsked, _now.subtract(const Duration(days: 90)));

      final edition = readSignedEdition(
        utf8.decode(prepared!.fileBytes),
        keys: key.keys,
      );
      expect(edition.editionDate, _today);
      expect([for (final s in edition.stories) s.id], [uuid(2), uuid(1)]);
      expect(edition.retractedIds, [uuid(9)]);
      expect(edition.publishedAt, DateTime.utc(2026, 12, 15, 13, 7, 42));
      final story = edition.stories.first;
      expect(story.updatedAt, DateTime.utc(2026, 12, 14, 8, 30, 15));
      expect(
        story.primarySource.url,
        'https://pubmed.ncbi.nlm.nih.gov/43000002/',
      );
      expect(story.primarySource.identifiers.pmid, '43000002');
      expect(story.primarySource.credit, isNull);
      expect(story.correctionNote, isNull);

      final state = prepared.state;
      expect(state.runId, 1);
      expect(state.date, _today);
      expect(state.storyIds, [uuid(2), uuid(1)]);
      expect(state.retractedIds, [uuid(9)]);
      expect(state.keyId, '2000-01');
      expect(state.payloadSha256, sha256OfBytes(prepared.envelope.payload));
      expect(state.publishedAt, edition.publishedAt);
    });

    test('credits a trial record with the date it was read', () async {
      final desk = FakePublishDesk(
        queued: [
          _queued([1]),
        ],
        stories: [
          goodStory(
            1,
            nct: 'NCT01234567',
            registryMetadata: 'Overall status: COMPLETED',
          ),
        ],
      );
      final prepared = await job(desk).prepare(OpenSslSigner(key.path));
      final story = prepared!.envelope.payload;
      final edition = Edition.fromBytes(story);
      expect(
        edition.stories.single.primarySource.credit,
        'Trial details from ClinicalTrials.gov record NCT01234567, read on '
        '10 December 2026, summarized by Chairside.',
      );
      expect(
        edition.stories.single.primarySource.identifiers.nct,
        'NCT01234567',
      );
    });

    test('publishes a correction to a story already in the edition', () async {
      const note = 'An earlier version said the trial ran for six days.';
      final desk = FakePublishDesk(
        queued: [
          _queued([1, 2]),
        ],
        stories: [
          goodStory(
            1,
            status: EditorialStatus.published,
            editionDate: _today,
            correctionNote: note,
          ),
          goodStory(2),
        ],
      );
      final prepared = await job(desk).prepare(OpenSslSigner(key.path));
      final edition = Edition.fromBytes(prepared!.envelope.payload);
      expect(edition.stories.first.correctionNote, note);
    });

    test('leaves out a retracted ID that is back in the edition', () async {
      final desk = FakePublishDesk(
        queued: [
          _queued([1]),
        ],
        stories: [goodStory(1)],
        retracted: [uuid(1), uuid(7)],
      );
      final prepared = await job(desk).prepare(OpenSslSigner(key.path));
      expect(prepared!.state.retractedIds, [uuid(7)]);
    });

    Future<String> failure(
      FakePublishDesk desk, {
      Map<String, String>? keys,
    }) async {
      try {
        await job(desk, keys: keys).prepare(OpenSslSigner(key.path));
      } on PublishFailure catch (error) {
        expect(desk.failed[_today], error.message);
        expect(desk.runs[1]?.status, RunStatus.failed);
        expect(
          desk.runs[1]?.reason,
          error.message.length > 500 ? isNotNull : error.message,
        );
        return error.message;
      }
      fail('The edition was published');
    }

    test(
      'stops on a rule the text breaks, naming the rule and story',
      () async {
        final message = await failure(
          FakePublishDesk(
            queued: [
              _queued([1, 2]),
            ],
            stories: [
              goodStory(1),
              goodStory(
                2,
                headline:
                    'A breakthrough medicine helped prevent vomiting after '
                    'chemotherapy.',
              ),
            ],
          ),
        );
        expect(message, contains('one check failed'));
        expect(message, contains('Story "A breakthrough medicine'));
        expect(message, contains(uuid(2)));
        expect(message, contains('breakthrough in headline'));
        expect(message, isNot(contains(uuid(1))));
        final public = forPublicLog(message);
        expect(public, contains('Story ${uuid(2)}: breakthrough in headline'));
        expect(public, isNot(contains('medicine')));
        expect(public, isNot(contains('("')));
      },
    );

    test('stops on a correction note that breaks a rule', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
          stories: [
            goodStory(
              1,
              status: EditorialStatus.published,
              editionDate: _today,
              correctionNote: 'We fixed a number!',
            ),
          ],
        ),
      );
      expect(message, contains('exclamation_mark in correction_note'));
    });

    test('stops when the gate fails on today\'s scores', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
          stories: [
            goodStory(
              1,
              modelScores: Subscores(
                evidenceStage: 22,
                patientRelevance: 20,
                clarity: 24,
                constructiveHope: 10,
              ),
            ),
          ],
        ),
      );
      expect(message, contains('the gate: hope 10 is below 18'));
    });

    test('stops on a story that is not approved', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
          stories: [goodStory(1, status: EditorialStatus.needsReview)],
        ),
      );
      expect(message, contains('it is needs_review'));
    });

    test('stops on a story published in another edition', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
          stories: [
            goodStory(
              1,
              status: EditorialStatus.published,
              editionDate: CalendarDate(2026, 12, 14),
            ),
          ],
        ),
      );
      expect(message, contains('in the edition for 2026-12-14'));
    });

    test('stops on a story that is flagged', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
          stories: [goodStory(1, retraction: RetractionStatus.flagged)],
        ),
      );
      expect(message, contains('retraction status is flagged'));
    });

    test('stops when the source text is gone', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
          stories: [goodStory(1, publicText: null)],
        ),
      );
      expect(message, contains('purged'));
    });

    test('stops when the source is no longer listed', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
          stories: [goodStory(1, sourceId: 'retired_source')],
        ),
      );
      expect(message, contains('no longer in the source list'));
    });

    test('stops on a story missing from the desk', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
        ),
      );
      expect(message, contains('${uuid(1)} is not in the desk'));
    });

    test('stops when the reservation for supportive care is broken', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1, 2, 3, 4, 5]),
          ],
          stories: [
            for (var n = 1; n <= 5; n++) goodStory(n, isSupportiveCare: false),
          ],
          others: [
            for (final n in [6, 7])
              EditionEntry(
                id: uuid(n),
                isSupportiveCare: true,
                retraction: RetractionStatus.clear,
              ),
          ],
        ),
      );
      expect(message, contains('edition_supportive_reserve'));
    });

    test('stops when the key is not one the app trusts', () async {
      final message = await failure(
        FakePublishDesk(
          queued: [
            _queued([1]),
          ],
          stories: [goodStory(1)],
        ),
        keys: const {},
      );
      expect(message, contains('not one the app trusts'));
    });

    test('publishes only the newest queued edition', () async {
      final desk = FakePublishDesk(
        queued: [
          _queued([2], date: _today.addDays(-1)),
          _queued([1]),
        ],
        stories: [goodStory(1), goodStory(2)],
      );
      final prepared = await job(desk).prepare(OpenSslSigner(key.path));
      expect(prepared!.state.date, _today);
      expect(desk.claimed, [_today]);
      expect(desk.failed.keys, [_today.addDays(-1)]);
      expect(desk.failed.values.single, contains('only the newest edition'));
    });

    test('releases a claim left by a run that stopped', () async {
      final desk = FakePublishDesk(
        queued: [
          QueuedEdition(
            date: _today,
            storyIds: [uuid(1)],
            publishStartedAt: _now.subtract(const Duration(minutes: 5)),
          ),
        ],
        stories: [goodStory(1)],
      );
      expect(await job(desk).prepare(OpenSslSigner(key.path)), isNull);
      expect(desk.failed[_today], contains('stopped before it confirmed'));
      expect(desk.runs, isEmpty);
    });
  });

  group('confirm', () {
    late FakePublishDesk desk;
    late PreparedEdition prepared;

    setUp(() async {
      desk = FakePublishDesk(
        queued: [
          _queued([1]),
        ],
        stories: [goodStory(1)],
      );
      prepared = (await job(desk).prepare(OpenSslSigner(key.path)))!;
    });

    test(
      'waits for the new file, verifies it and marks it published',
      () async {
        final asked = <Uri>[];
        var calls = 0;
        await job(desk).confirm(
          prepared.state,
          prepared.fileBytes,
          fetch: (url) async {
            asked.add(url);
            calls++;
            return calls < 3
                ? (status: 404, body: Uint8List(0))
                : (status: 200, body: prepared.fileBytes);
          },
        );
        expect(calls, 3);
        expect(asked.first.path, '/edition/v1/latest.json');
        expect(asked.first.host, 'readchairside.com');
        expect(asked.first.queryParameters['check'], hasLength(16));
        final published = desk.published.single;
        expect(published.date, _today);
        expect(published.storyIds, [uuid(1)]);
        expect(published.keyId, '2000-01');
        expect(published.payloadSha256, prepared.state.payloadSha256);
        expect(published.publishedAt, prepared.state.publishedAt);
        expect(desk.runs[1]?.status, RunStatus.succeeded);
        expect(desk.failed, isEmpty);
      },
    );

    test('fails when the old file is still served', () async {
      final other = utf8.encode('{"format": "chairside.signed-edition"}');
      await expectLater(
        job(desk).confirm(
          prepared.state,
          prepared.fileBytes,
          fetch: (_) async => (status: 200, body: Uint8List.fromList(other)),
          attempts: 3,
        ),
        throwsA(isA<PublishFailure>()),
      );
      expect(desk.published, isEmpty);
      expect(desk.failed[_today], contains('did not serve it after 3 tries'));
      expect(desk.runs[1]?.status, RunStatus.failed);
    });

    test('fails when the file is not the one that was signed', () async {
      final other = await (() async {
        final again = FakePublishDesk(
          queued: [
            _queued([2]),
          ],
          stories: [goodStory(2)],
        );
        return (await job(again).prepare(OpenSslSigner(key.path)))!.fileBytes;
      })();
      await expectLater(
        job(desk).confirm(
          prepared.state,
          other,
          fetch: (_) async => (status: 200, body: other),
        ),
        throwsA(
          isA<PublishFailure>().having(
            (e) => e.message,
            'message',
            contains('not the one that was signed'),
          ),
        ),
      );
      expect(desk.published, isEmpty);
    });

    test('fails when the app would not trust the live file', () async {
      await expectLater(
        job(
          desk,
          keys: const {
            '2000-01': '11qYAYKxCrfVS/7TyWQHOg7hcvPapiMlrwIaaPcHURo=',
          },
        ).confirm(
          prepared.state,
          prepared.fileBytes,
          fetch: (_) async => (status: 200, body: prepared.fileBytes),
        ),
        throwsA(
          isA<PublishFailure>().having(
            (e) => e.message,
            'message',
            contains('does not pass the app'),
          ),
        ),
      );
      expect(desk.published, isEmpty);
    });

    test('records a desk error as a failure', () async {
      desk.failMarkPublished = StateError('connection lost');
      await expectLater(
        job(desk).confirm(
          prepared.state,
          prepared.fileBytes,
          fetch: (_) async => (status: 200, body: prepared.fileBytes),
        ),
        throwsA(isA<PublishFailure>()),
      );
      expect(desk.failed[_today], contains('connection lost'));
    });

    test('fail marks the edition and the run failed', () async {
      await job(desk).fail(prepared.state, 'The deploy to Cloudflare failed.');
      expect(desk.failed[_today], 'The deploy to Cloudflare failed.');
      expect(desk.runs[1]?.status, RunStatus.failed);
    });
  });

  group('PublishState', () {
    test('round-trips through JSON', () {
      final state = PublishState(
        runId: 4,
        date: _today,
        storyIds: [uuid(1)],
        retractedIds: [uuid(2)],
        keyId: '2026-12',
        payloadSha256: 'a' * 64,
        publishedAt: DateTime.utc(2026, 12, 15, 13, 7),
      );
      final back = PublishState.fromJson(
        jsonDecode(jsonEncode(state.toJson())),
      );
      expect(back.toJson(), state.toJson());
    });

    test('refuses anything else', () {
      expect(
        () => PublishState.fromJson({'run_id': 'x'}),
        throwsFormatException,
      );
    });
  });

  group('signing', () {
    test('keyIdFor finds the trusted ID or refuses the key', () {
      expect(keyIdFor(key.publicKey, key.keys), '2000-01');
      expect(
        () => keyIdFor(key.publicKey, const {}),
        throwsA(isA<SigningException>()),
      );
    });

    test('OpenSslSigner signs what the app verifies', () async {
      final signer = OpenSslSigner(key.path);
      expect(await signer.publicKey(), key.publicKey);
      final message = utf8.encode('{"hello":"world"}');
      final signature = await signer.sign(message);
      final envelope = SignedEditionEnvelope(
        keyId: '2000-01',
        payload: message,
        signature: signature,
      );
      expect(
        () => checkEditionSignature(envelope, keys: key.keys),
        returnsNormally,
      );
    });

    test('OpenSslSigner refuses a key that is not Ed25519', () async {
      final ec = await TestKey.create(algorithm: 'EC');
      addTearDown(ec.delete);
      await expectLater(
        OpenSslSigner(ec.path).publicKey(),
        throwsA(isA<SigningException>()),
      );
    });

    test('OpenSslSigner reports a missing key without naming it', () async {
      await expectLater(
        OpenSslSigner('/nonexistent/key.pem').publicKey(),
        throwsA(
          isA<SigningException>().having(
            (e) => e.message,
            'message',
            'The signing key file is missing',
          ),
        ),
      );
      await expectLater(
        OpenSslSigner('/nonexistent/key.pem').sign([1]),
        throwsA(isA<SigningException>()),
      );
    });
  });

  group('make_edition_key.sh', () {
    test('makes a key the signer reads, and prints its public half', () async {
      final dir = await Directory.systemTemp.createTemp('chairside_newkey_');
      addTearDown(() => dir.delete(recursive: true));
      final made = await Process.run('bash', [
        'tool/make_edition_key.sh',
        dir.path,
      ]);
      expect(made.exitCode, 0, reason: '${made.stderr}');
      final output = made.stdout as String;
      final keyId = RegExp(
        r'^Key ID: (\S+)$',
        multiLine: true,
      ).firstMatch(output)![1]!;
      final public = RegExp(
        r'^Public key: (\S+)$',
        multiLine: true,
      ).firstMatch(output)![1]!;
      expect(keyId, matches(keyIdPattern));
      final file = File('${dir.path}/edition-signing-key-$keyId.pem');
      expect(file.existsSync(), isTrue);
      expect(file.statSync().modeString(), 'rw-------');
      final signer = OpenSslSigner(file.path);
      expect(base64.encode(await signer.publicKey()), public);
      expect(keyIdFor(await signer.publicKey(), {keyId: public}), keyId);

      final again = await Process.run('bash', [
        'tool/make_edition_key.sh',
        dir.path,
      ]);
      expect(again.exitCode, 1, reason: 'never overwrites a key');
    });

    test('refuses to write inside a git checkout', () async {
      final made = await Process.run('bash', ['tool/make_edition_key.sh', '.']);
      expect(made.exitCode, 1);
      expect(made.stderr, contains('git checkout'));
    });
  });

  group('stored values', () {
    test('primarySourceFromJson reads the stored source', () {
      final source = primarySourceFromJson(goodStory(1).primarySource);
      expect(source.publishedOn, CalendarDate(2026, 12, 10));
      expect(source.credit, isNull);
    });

    test('primarySourceFromJson refuses a broken source', () {
      final stored = goodStory(1).primarySource;
      for (final broken in [
        {...stored}..remove('title'),
        {...stored, 'published_on': '10 Dec 2026'},
        {...stored, 'url': 'http://example.org/'},
        {
          ...stored,
          'identifiers': {'doi': 'not a doi'},
        },
        {...stored, 'identifiers': 'x'},
      ]) {
        expect(
          () => primarySourceFromJson(broken),
          throwsA(anyOf(isFormatException, isArgumentError)),
          reason: '$broken',
        );
      }
    });

    test('glossaryFromJson and subscoresFromJson refuse bad shapes', () {
      expect(() => glossaryFromJson({}), throwsFormatException);
      expect(
        () => glossaryFromJson([
          {'term': 'x'},
        ]),
        throwsFormatException,
      );
      expect(
        () => subscoresFromJson({'evidence_stage_score': 30}),
        throwsFormatException,
      );
      expect(
        subscoresFromJson(
          Subscores(
            evidenceStage: 1,
            patientRelevance: 2,
            clarity: 3,
            constructiveHope: 4,
          ).toJson(),
        ).composite,
        10,
      );
    });
  });

  group('public log scrubbing and edge headers', () {
    test(
      'recheckSources scrubs unpublished headlines from log messages',
      () async {
        final transport = FakeTransport()
          ..on(
            'https://clinicaltrials.gov/api/v2/studies/NCT01234567',
            FakeResponse(503),
          );
        final fetcher = fakeFetcher(transport);
        final rechecker = SourceRechecker(
          crossref: CrossrefClient(fetcher, mailto: 'editorial@example.org'),
          trials: ClinicalTrialsLookup(fetcher),
        );
        final logs = <String>[];
        final story = goodStory(
          1,
          headline: 'Secret draft headline for chemotherapy nausea.',
          nct: 'NCT01234567',
          integrity: {
            'registry': {'nct': 'NCT01234567', 'found': true},
          },
        );
        final problems = await recheckSources([story], rechecker, logs.add);
        expect(problems, isEmpty);
        expect(logs, hasLength(1));
        expect(logs.single, contains('Story ${uuid(1)}'));
        expect(logs.single, isNot(contains('Secret draft headline')));
      },
    );

    test('forPublicLog strips multiline story headlines and excerpts', () {
      final label = storyLabel(uuid(1), 'First line\nSecond line');
      expect(label, isNot(contains('\n')));
      final described = describe(
        const Finding(
          RuleId.breakthrough,
          'why_it_matters',
          'Uses hype',
          excerpt: 'line one\nline two',
        ),
      );
      expect(described, isNot(contains('\n')));
      final public = forPublicLog('$label: $described');
      expect(
        public,
        'Story ${uuid(1)}: breakthrough in why_it_matters: Uses hype',
      );
      expect(public, isNot(contains('First line')));
      expect(public, isNot(contains('line two')));
    });

    test('edge/edition/_headers keeps strict cache and security policies', () {
      final headers = File('../../edge/edition/_headers').readAsStringSync();
      final lines = headers.split('\n');
      final start = lines.indexOf('/*');
      expect(start, greaterThanOrEqualTo(0));
      final rules = lines
          .skip(start + 1)
          .takeWhile((line) => line.startsWith('  '))
          .map((line) => line.trim())
          .toList();
      final csp = rules
          .where((l) => l.toLowerCase().startsWith('content-security-policy:'))
          .toList();
      expect(csp, hasLength(1));
      expect(csp.single, contains("default-src 'none'"));
      expect(rules, contains('Cache-Control: public, max-age=300'));
      expect(
        rules.any((l) => l.startsWith('Strict-Transport-Security:')),
        isTrue,
      );
      expect(rules, contains('X-Content-Type-Options: nosniff'));
      expect(rules, contains('X-Frame-Options: DENY'));
      expect(rules, contains('Referrer-Policy: no-referrer'));
      expect(
        rules.any((l) => l.toLowerCase().startsWith('set-cookie:')),
        isFalse,
      );
    });
  });
}
