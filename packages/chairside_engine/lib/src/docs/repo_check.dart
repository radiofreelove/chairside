import 'dart:async';
import 'dart:io';

import 'codegen_files.dart';
import 'config_checks.dart';
import 'document_checks.dart';
import 'repository_files.dart';
import 'safety_checks.dart';

/// One check on the whole repository.
///
/// It returns every problem as one line that names the file, and nothing when
/// all is well.
typedef RepoCheck = FutureOr<List<String>> Function(
  Directory root,
  RepositoryFiles files,
);

/// The ten checks that every change has to pass, by name.
final Map<String, RepoCheck> repoChecks = {
  'docs_index_coverage': (_, files) => docsIndexCoverage(files),
  'wiki_structure_and_sidebar': (_, files) => wikiStructureAndSidebar(files),
  'markdown_link_and_anchor_integrity': (_, files) =>
      markdownLinkAndAnchorIntegrity(files),
  'wiki_examples_live_test': (_, files) => wikiExamplesLiveTest(files),
  'house_style_docs': (_, files) => houseStyleDocs(files),
  'design_token_and_swift_codegen_parity': (root, _) async =>
      (await CodegenFiles.of(root)).problems,
  'config_and_doc_parity': (_, files) => configAndDocParity(files),
  'zero_banned_vendors_and_secrets': (_, files) =>
      zeroBannedVendorsAndSecrets(files),
  'workflow_sha_pinning_and_permissions': (_, files) =>
      workflowShaPinningAndPermissions(files),
  'fonts_and_notices_integrity': (_, files) => fontsAndNoticesIntegrity(files),
};
