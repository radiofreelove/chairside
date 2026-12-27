import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_site/chairside_site.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('builds all 9 zero-JS routes with strict CSP, 24 lifelines, crisis links, and Amanda dedication', () async {
    final repoRoot = File('config/design_tokens.json').existsSync()
        ? Directory.current.path
        : p.normalize(p.join(Directory.current.path, '..', '..'));
    final tempDir = Directory.systemTemp.createTempSync('chairside-site-test-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    await ChairsideSiteBuilder(repoRoot: repoRoot).build(tempDir.path);

    for (final route in ChairsideSiteBuilder.expectedRoutes) {
      final file = File(p.join(tempDir.path, route));
      expect(file.existsSync(), isTrue, reason: 'Missing route $route');
      final html = file.readAsStringSync();
      expect(
        html.contains('<script'),
        isFalse,
        reason: '$route contains <script',
      );
      expect(
        html.contains('<style'),
        isFalse,
        reason: '$route contains <style',
      );
      expect(
        html.contains(' style="'),
        isFalse,
        reason: '$route contains inline style',
      );
      expect(
        RegExp(r'<h1[\s>]').allMatches(html).length,
        equals(1),
        reason: '$route needs single h1',
      );
      expect(
        html.contains('href="#main-content"'),
        isTrue,
        reason: '$route missing skip link',
      );
    }

    final aboutHtml = File(p.join(tempDir.path, 'about', 'index.html'))
        .readAsStringSync();
    expect(aboutHtml.contains(AppCopy.dedicationHeading), isTrue);
    expect(aboutHtml.contains(AppCopy.dedicationParagraphOne), isTrue);
    expect(aboutHtml.contains(AppCopy.dedicationParagraphTwo), isTrue);

    final supportHtml = File(p.join(tempDir.path, 'support', 'index.html'))
        .readAsStringSync();
    expect(supportHtml.contains('tel:988'), isTrue);
    expect(supportHtml.contains('tel:8887939355'), isTrue);

    final guideHtml = File(p.join(tempDir.path, 'field-guide', 'index.html'))
        .readAsStringSync();
    expect('lifeline-card'.allMatches(guideHtml).length, equals(24));

    expect(
      File(p.join(tempDir.path, 'assets', 'styles.css')).existsSync(),
      isTrue,
    );
    expect(File(p.join(tempDir.path, '_headers')).existsSync(), isTrue);
  });
}
