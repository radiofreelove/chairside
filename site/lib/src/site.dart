import 'layout.dart';
import 'pages/about.dart';
import 'pages/accessibility.dart';
import 'pages/corrections.dart';
import 'pages/editorial_standards.dart';
import 'pages/home.dart';
import 'pages/not_found.dart';
import 'pages/privacy.dart';
import 'pages/support.dart';

/// Every page on readchairside.com, in navigation order.
final List<SitePage> sitePages = [
  const SitePage(
    path: '/',
    lastModified: '2026-12-18',
    file: 'index.html',
    title: '',
    description:
        'A short daily edition of plain-language cancer research news for people in treatment '
        'and those beside them. Checked against sources. Nothing tracked.',
    content: homePage,
  ),
  const SitePage(
    path: '/about',
    lastModified: '2026-12-16',
    file: 'about.html',
    title: 'About',
    navLabel: 'About',
    inNav: true,
    inFooter: true,
    description: 'Who makes Chairside, who edits it, how it is paid for, and how to reach the editor.',
    content: aboutPage,
  ),
  const SitePage(
    path: '/editorial-standards',
    file: 'editorial-standards.html',
    title: 'Editorial standards',
    navLabel: 'Editorial standards',
    inNav: true,
    inFooter: true,
    description:
        'How Chairside chooses, drafts, checks and corrects its cancer research stories, '
        'including how AI assistance is used and how a person approves every story.',
    content: editorialStandardsPage,
  ),
  const SitePage(
    path: '/corrections',
    lastModified: '2026-12-16',
    file: 'corrections.html',
    title: 'Corrections',
    navLabel: 'Corrections',
    inFooter: true,
    description:
        'How to report an error in a Chairside story, what the editor does next, and the log of '
        'every correction and retraction.',
    content: correctionsPage,
  ),
  const SitePage(
    path: '/accessibility',
    lastModified: '2026-12-16',
    file: 'accessibility.html',
    title: 'Accessibility',
    navLabel: 'Accessibility',
    inFooter: true,
    description:
        'How Chairside works with VoiceOver, larger text, warm dark and high-contrast colors, '
        'reduced motion and one-handed use, in the app and on this website.',
    content: accessibilityPage,
  ),
  const SitePage(
    path: '/privacy',
    file: 'privacy.html',
    title: 'Privacy',
    navLabel: 'Privacy',
    inNav: true,
    inFooter: true,
    description:
        'Chairside collects no personal data: no accounts, no analytics, no advertising and no '
        'tracking, in the app or on this website.',
    content: privacyPage,
  ),
  const SitePage(
    path: '/support',
    lastModified: '2026-12-16',
    file: 'support.html',
    title: 'Support',
    navLabel: 'Support',
    inNav: true,
    inFooter: true,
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
