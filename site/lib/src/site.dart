import 'layout.dart';
import 'pages/editorial_standards.dart';
import 'pages/home.dart';
import 'pages/not_found.dart';
import 'pages/privacy.dart';
import 'pages/support.dart';

/// Every page on readchairside.com, in navigation order.
final List<SitePage> sitePages = [
  const SitePage(
    path: '/',
    file: 'index.html',
    title: '',
    description:
        'Chairside is a short daily edition of plain-language cancer research news for people in '
        'treatment and those beside them. No account, nothing tracked.',
    content: homePage,
  ),
  const SitePage(
    path: '/editorial-standards',
    file: 'editorial-standards.html',
    title: 'Editorial standards',
    navLabel: 'Editorial standards',
    inNav: true,
    description:
        'How Chairside chooses, drafts, checks and corrects its cancer research stories, '
        'including how AI assistance is used and how a person approves every story.',
    content: editorialStandardsPage,
  ),
  const SitePage(
    path: '/privacy',
    file: 'privacy.html',
    title: 'Privacy',
    navLabel: 'Privacy',
    inNav: true,
    description:
        'Chairside collects no personal data: no accounts, no analytics, no advertising and no '
        'tracking, in the app or on this website.',
    content: privacyPage,
  ),
  const SitePage(
    path: '/support',
    file: 'support.html',
    title: 'Support',
    navLabel: 'Support',
    inNav: true,
    description: 'Help with the Chairside app, answers to common questions, and how to report an error in a story.',
    content: supportPage,
  ),
  const SitePage(
    path: '/404',
    file: '404.html',
    title: 'Page not found',
    description: 'This page is not on readchairside.com. Try the home page, the support page or the privacy policy.',
    content: notFoundPage,
    inSitemap: false,
  ),
];
