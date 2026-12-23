import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_engine/chairside_engine.dart';

import 'fake_d1.dart';
import 'sample_stories.dart';
import 'sources.dart';

/// Puts [edition] and its invented stories into [database], as if they had
/// been published.
Future<void> publishStored(
  FakeD1 database,
  Edition edition, {
  required String keyId,
}) async {
  final stores = PipelineStores(database.client(), registry);
  final now = edition.publishedAt;
  for (final story in edition.stories) {
    final study = studyFor(int.parse(story.id.split('-').last), fetchedAt: now);
    await stores.studies.saveIntake(studies: [study], seen: const [], now: now);
    await stores.stories.approve(
      story,
      study: study,
      audit: const {},
      isLive: true,
      now: now,
    );
  }
  await stores.stories.recordEdition(
    await signEditionPayload(
      payload: utf8.encode(jsonEncode(edition.toJson())),
      keyId: keyId,
      signer: await sampleEditionSigner(),
    ),
  );
}
