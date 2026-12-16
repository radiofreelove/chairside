# repo_check

Checks that keep the Chairside repository consistent with [AGENTS.md](../../AGENTS.md). CI runs them on every push and pull request.

```sh
dart run tools/repo_check/bin/repo_check.dart           # run every check from the repository root
dart run tools/repo_check/bin/repo_check.dart --list    # list the checks
dart run tools/repo_check/bin/repo_check.dart --only secrets --only fonts
```

Exit codes: 0 clean, 1 findings, 2 usage error. With `GITHUB_ACTIONS=true` in the environment, findings print as GitHub annotations.

The checks are described in [docs/development.md](../../docs/development.md#repository-checks). Each lives in `lib/src/checks/` and implements `Check`; add new ones to `allChecks()` in `lib/src/runner.dart` with tests in `test/`.

`bin/wiki_export.dart` checks the `wiki/` folder and writes its pages with relative links made absolute, for the "Wiki sync" workflow:

```sh
dart run tools/repo_check/bin/wiki_export.dart --out /tmp/wiki-pages
```

See [docs/development.md](../../docs/development.md#the-wiki).

The scanner skips `.git`, `.dart_tool`, `build`, `Pods` and similar generated folders, and treats files with NUL bytes or font and image extensions as binary.
