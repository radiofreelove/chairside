// Try Chairside's draft rules on any passage and source by hand. No API
// key, database or network is needed. See the usage text in
// lib/src/check_command.dart, or run with --help.

import 'dart:convert';
import 'dart:io';

import 'package:chairside_rules/src/check_command.dart';

void main(List<String> args) {
  exitCode = runCheck(
    args,
    readFile: (path) {
      try {
        return File(path).readAsStringSync();
      } on FileSystemException {
        return null;
      }
    },
    readInput: () {
      if (stdin.hasTerminal) {
        stderr.writeln('Type the passage, then press Control-D.');
      }
      return const Utf8Decoder(allowMalformed: true).convert([
        for (
          var byte = stdin.readByteSync();
          byte != -1;
          byte = stdin.readByteSync()
        )
          byte,
      ]);
    },
    out: stdout,
    err: stderr,
  );
}
