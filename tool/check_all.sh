#!/usr/bin/env bash
set -euo pipefail

dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
flutter analyze apps/chairside_app
./tool/api_docs.sh
dart test packages/chairside_core packages/chairside_a2ui packages/chairside_engine
dart run chairside_engine check
dart run chairside_engine check-sentence --example
dart run chairside_engine wiki-export --out /tmp/chairside-wiki-check
dart run chairside_site --offline-seed
dart test apps/chairside_site
(cd apps/chairside_app && flutter test)
