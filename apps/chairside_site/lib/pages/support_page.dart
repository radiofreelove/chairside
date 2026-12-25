import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/icons.dart';
import '../components/inner_page.dart';
import '../components/prose.dart';
import '../site_inputs.dart';

/// Answers about the app, and how to reach the publisher.
class SupportPage extends StatelessComponent {
  /// Creates the page.
  const SupportPage(this.inputs, {super.key});

  /// What the website is built from.
  final SiteInputs inputs;

  @override
  Component build(BuildContext context) => InnerPage(
    tokens: inputs.tokens,
    title: 'Help and support',
    lead: 'Answers about the app, and how to reach us.',
    sections: [
      PageSection('urgent', 'If you need medical help', [
        paragraph(
          'In an emergency in the United States, **call 911**. For questions '
          'about symptoms, medicines, or treatment, call your care team. '
          'Chairside cannot answer them.',
        ),
      ]),
      PageSection('editions', 'Editions', [
        _answer(
          'When does a new edition come out?',
          'Usually once a day, in the morning in the United States. On a day '
              'when no story passes every check, the last edition stays in '
              'place. Its date is always at the top.',
        ),
        _answer(
          'Why does an edition have only one or two stories?',
          'There is no minimum. ${Edition.maxStories} is the most, and only '
              'stories that pass every check are published.',
        ),
        _answer(
          "Why does the app say that an edition couldn't be checked?",
          'The app checks a signature on every edition. When that check '
              'fails, it keeps the last edition that passed. Press '
              '${AppCopy.retry} in the app to check again, or try again later. '
              'If it keeps happening, update the app, and then write to us.',
        ),
        _answer(
          'Can I read without a connection?',
          'Yes. The last edition and your saved stories stay on your device.',
        ),
      ]),
      PageSection('reading', 'Reading comfortably', [
        _answer(
          'How do I make the text larger?',
          "The app follows your device's text size. For more, press "
              '${AppCopy.dockComfort} and choose ${AppCopy.textLarger} or '
              '${AppCopy.textLargest}.',
        ),
        _answer(
          'How do I make the screen darker?',
          'Press ${AppCopy.dockComfort} and choose ${AppCopy.lookEvening}. '
              '${AppCopy.lookMatch} follows the light or dark setting of your '
              'device.',
        ),
        _answer(
          'Can the buttons move to my left hand?',
          'Yes. Press ${AppCopy.dockComfort} and choose '
              '${AppCopy.handLeft}.',
        ),
        _answer(
          'Can the app read to me?',
          'Yes. Press ${AppCopy.listenOff} on a story. While it reads, you '
              'can press ${AppCopy.listenPause}, ${AppCopy.listenResume} from '
              'the same place, or ${AppCopy.listenOn}. If you leave the app, '
              'reading pauses on its own and does not start again until you '
              'press ${AppCopy.listenResume}. The voice is on your device, and '
              'nothing is sent anywhere.',
        ),
      ]),
      PageSection('visits', 'Getting ready for a visit', [
        _answer(
          'How do I bring a story to my oncologist?',
          'Press ${AppCopy.saveOff} on the story. You can add a private '
              'question. Everything you saved is under '
              '${AppCopy.dockVisitPrep}, where you can share or print it.',
        ),
        _answer(
          'Who can see my questions and notes?',
          'Nobody but you, unless you share or print them or someone uses '
              'your device. They are never sent to us. '
              '[Read the privacy policy](/privacy)',
        ),
        _answer(
          'How do I delete them?',
          'Press ${AppCopy.visitRemove} next to a story under '
              '${AppCopy.dockVisitPrep}. If a story has a private question or '
              'came from an earlier edition, the app asks you to confirm right '
              'there before removing it. After a story is removed, you can '
              'press ${AppCopy.visitUndo} to bring it back. Deleting the app '
              'deletes everything.',
        ),
      ]),
      PageSection('app', 'About the app', [
        _answer(
          'What does it run on?',
          'iPhone and iPad with iOS 17 or later.',
        ),
        _answer(
          'What does it cost?',
          'Nothing. There are no ads and nothing to buy.',
        ),
        _answer(
          'Where is it available?',
          'In the App Store in the United States once it is released. This '
              'website shows a link as soon as the app is there.',
          isShown: inputs.launch.appStoreUrl == null,
        ),
        _answer(
          'Where is it available?',
          'In the App Store in the United States.',
          isShown: inputs.launch.appStoreUrl != null,
        ),
      ]),
      PageSection('contact', 'Write to us', [
        paragraph(
          'Email [${AppLinks.reportEmail}](mailto:${AppLinks.reportEmail}) '
          'about an error in a story, a problem with the app, or a barrier '
          'that keeps you from reading. Please leave out details about your '
          'health. We cannot give medical advice.',
        ),
      ]),
    ],
  );

  static Component _answer(
    String question,
    String answer, {
    bool isShown = true,
  }) => isShown
      ? details(open: true, [
          summary([.text(question), LineIcon.unfold.draw(classes: 'unfold')]),
          paragraph(answer),
        ])
      : const Component.empty();
}
