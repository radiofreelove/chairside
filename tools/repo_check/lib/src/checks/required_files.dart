import '../check.dart';
import '../repo.dart';

/// Files every checkout must have.
final class RequiredFilesCheck implements Check {
  RequiredFilesCheck({List<String>? required})
    : required = required ?? defaultRequired;

  static const defaultRequired = [
    'README.md',
    'AGENTS.md',
    'CLAUDE.md',
    'LICENSE',
    'SECURITY.md',
    'CONTRIBUTING.md',
    'THIRD_PARTY_NOTICES.md',
    '.gitignore',
    '.gitattributes',
    '.editorconfig',
    'analysis_options.yaml',
    'pubspec.yaml',
    'config/gemini_models.json',
    'assets/fonts/fonts.json',
    'docs/README.md',
    'docs/roadmap.md',
    'docs/architecture.md',
    '.github/workflows/ci.yml',
  ];

  final List<String> required;

  @override
  String get name => 'required_files';

  @override
  String get description => 'Core files such as README.md and AGENTS.md exist.';

  @override
  List<Finding> run(Repo repo) => [
    for (final path in required)
      if (!repo.files.contains(path))
        Finding(name, path, 'Required file is missing'),
  ];
}
