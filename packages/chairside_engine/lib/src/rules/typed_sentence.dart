import 'package:chairside_core/chairside_core.dart';

/// What the rules say about [sentence] when it is based on [source].
///
/// The source counts as an article in a journal. The command `check-sentence`
/// and the examples in the wiki both go through here, so a reader who tries an
/// example at home gets the answer that the page shows.
List<Finding> checkTypedSentence(String sentence, String source) =>
    checkSentence(
      sentence,
      SourceRecord(
        sourceId: 'typed_in',
        authority: SourceAuthority.peerReviewedJournal,
        title: '',
        text: source,
        url: AppLinks.site,
        publishedOn: CalendarDate.parse('2027-01-01'),
        identifiers: const SourceIdentifiers(),
      ),
    );
