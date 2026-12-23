import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/jaspr.dart';

import 'pages/about_page.dart';
import 'pages/accessibility_page.dart';
import 'pages/corrections_page.dart';
import 'pages/editorial_standards_page.dart';
import 'pages/home_page.dart';
import 'pages/not_found_page.dart';
import 'pages/privacy_page.dart';
import 'pages/support_page.dart';
import 'site_inputs.dart';

/// Every page of the website, in the order of the footer.
enum SitePage {
  /// The front page.
  home(
    path: '/',
    linkText: 'Home',
    title: 'Chairside: a short daily edition of cancer research news',
    description:
        'At most six plain-language cancer research stories a day, each '
        'checked against its public source. No account, no ads, nothing '
        'tracked.',
    build: HomePage.new,
  ),

  /// Who publishes Chairside and why.
  about(
    path: '/about',
    linkText: 'About',
    title: 'About Chairside',
    description:
        'Who publishes Chairside, why software writes it, how it is paid for, '
        'and where to read the open-source code.',
    build: AboutPage.new,
  ),

  /// How stories are chosen, written, and checked.
  editorialStandards(
    path: '/editorial-standards',
    linkText: 'Standards',
    title: 'How Chairside makes and checks a story',
    description:
        'The full method: 12 public sources, the code rules, the AI models '
        'that draft and check, the scores, the spending limits, and what '
        'people do.',
    build: EditorialStandardsPage.new,
  ),

  /// Published corrections and retractions.
  corrections(
    path: '/corrections',
    linkText: 'Corrections',
    title: 'Chairside corrections and retractions',
    description:
        'Every correction and retraction in Chairside, with its date, the '
        'reason, and the source. Report an error by email.',
    build: CorrectionsPage.new,
  ),

  /// How the app and the website work for disabled readers.
  accessibility(
    path: '/accessibility',
    linkText: 'Accessibility',
    title: 'Accessibility of Chairside',
    description:
        'What Chairside does for low vision, screen readers, tired hands, and '
        'motion sensitivity, what is not tested yet, and how to report a '
        'barrier.',
    build: AccessibilityPage.new,
  ),

  /// The privacy policy.
  privacy(
    path: '/privacy',
    linkText: 'Privacy',
    title: 'Chairside privacy policy',
    description:
        'The app collects no data. What you save, write, and choose stays on '
        'your device, and this website has no cookies, scripts, or analytics.',
    build: PrivacyPage.new,
  ),

  /// Help with the app.
  support(
    path: '/support',
    linkText: 'Support',
    title: 'Chairside help and support',
    description:
        'Answers about editions, text size, visit prep, and saved stories, '
        'and how to reach the publisher by email.',
    build: SupportPage.new,
  ),

  /// What Cloudflare serves for an address that does not exist.
  notFound(
    path: '/404',
    linkText: 'Page not found',
    title: 'Page not found, Chairside',
    description:
        'This address does not lead to a page. The links here lead to the '
        'rest of the Chairside website.',
    build: NotFoundPage.new,
  );

  const SitePage({
    required this.path,
    required this.linkText,
    required this.title,
    required this.description,
    required this.build,
  });

  /// The address below the domain.
  final String path;

  /// The words on a link to this page.
  final String linkText;

  /// The title in the browser tab and in search results.
  final String title;

  /// One or two sentences for search results.
  final String description;

  /// Builds the content between the header and the footer.
  final Component Function(SiteInputs inputs) build;

  /// Whether search engines may list this page.
  bool get isListed => this != notFound;

  /// The file that holds this page.
  String get file => this == home ? '/index.html' : '$path.html';

  /// The full address.
  String get url => '${AppLinks.site}$path';
}
