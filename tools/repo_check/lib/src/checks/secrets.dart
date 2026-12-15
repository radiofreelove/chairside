import 'package:path/path.dart' as p;

import '../check.dart';
import '../repo.dart';

/// No credentials or signing material are committed.
final class SecretsCheck implements Check {
  static final _patterns = <(RegExp, String)>[
    (RegExp(r'AIza[0-9A-Za-z_\-]{35}'), 'Google API key'),
    (RegExp(r'-----BEGIN (?:[A-Z]+ )*PRIVATE KEY-----'), 'Private key block'),
    (RegExp(r'\bgh[pousr]_[A-Za-z0-9]{36,}'), 'GitHub token'),
    (RegExp(r'\bgithub_pat_[A-Za-z0-9_]{22,}'), 'GitHub fine-grained token'),
    (RegExp(r'\bsb_secret_[A-Za-z0-9_\-]{10,}'), 'Supabase secret key'),
    (RegExp(r'\bxox[abprs]-[A-Za-z0-9-]{10,}'), 'Slack token'),
    (RegExp(r'\bAKIA[0-9A-Z]{16}\b'), 'AWS access key'),
    (
      RegExp(
        r'\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}',
      ),
      'JSON Web Token',
    ),
  ];

  static const _secretExtensions = {
    '.p8',
    '.p12',
    '.pem',
    '.key',
    '.mobileprovision',
    '.keystore',
    '.jks',
    '.cer',
  };

  @override
  String get name => 'secrets';

  @override
  String get description =>
      'No API keys, tokens, private keys or signing files.';

  @override
  List<Finding> run(Repo repo) {
    final findings = <Finding>[];
    for (final file in repo.files) {
      final base = p.posix.basename(file);
      if (_secretExtensions.contains(p.posix.extension(base).toLowerCase())) {
        findings.add(
          Finding(name, file, 'Signing or key file; keep it out of git'),
        );
      }
      if ((base == '.env' || base.startsWith('.env.')) &&
          base != '.env.example') {
        findings.add(
          Finding(name, file, 'Environment file; keep it out of git'),
        );
      }
      final text = repo.text(file);
      if (text == null) {
        continue;
      }
      for (final (pattern, label) in _patterns) {
        for (final match in pattern.allMatches(text)) {
          findings.add(
            Finding(
              name,
              file,
              '$label; remove it and rotate the credential',
              line: lineOf(text, match.start),
            ),
          );
        }
      }
    }
    return findings;
  }
}
