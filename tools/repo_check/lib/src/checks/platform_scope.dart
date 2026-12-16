import 'package:path/path.dart' as p;

import '../check.dart';
import '../repo.dart';

/// Chairside ships on iPhone and iPad only. No Android, desktop or Firebase
/// project files belong in the repository.
final class PlatformScopeCheck implements Check {
  static const forbiddenDirectories = {
    'android',
    'windows',
    'linux',
    'macos',
    'fuchsia',
  };
  static const forbiddenFiles = {
    'AndroidManifest.xml',
    'google-services.json',
    'GoogleService-Info.plist',
    'firebase.json',
    '.firebaserc',
    'gradlew',
    'gradle.properties',
  };
  static const forbiddenExtensions = {'.gradle', '.kt', '.kts', '.java'};

  @override
  String get name => 'platform_scope';

  @override
  String get description => 'No Android, desktop or Firebase project files.';

  @override
  List<Finding> run(Repo repo) => [
    for (final dir in repo.directories)
      if (forbiddenDirectories.contains(p.posix.basename(dir)) ||
          dir == 'apps/reader/web')
        Finding(
          name,
          dir,
          dir == 'apps/reader/web'
              ? 'The reader app ships on iPhone and iPad only'
              : 'Platform folder outside the iPhone and iPad scope',
        ),
    for (final file in repo.files)
      if (forbiddenFiles.contains(p.posix.basename(file)) ||
          forbiddenExtensions.contains(p.posix.extension(file)))
        Finding(
          name,
          file,
          'File for a platform or service Chairside does not use',
        ),
  ];
}
