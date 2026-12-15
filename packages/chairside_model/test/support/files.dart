// Paths to the schemas and golden files, relative to the package root,
// where `dart test` runs.

import 'dart:convert';
import 'dart:io';

import 'mini_schema.dart';

String readGolden(String name) => File('test/goldens/$name').readAsStringSync();

Object? decodeGolden(String name) => jsonDecode(readGolden(name));

MiniSchema loadSchema(String name) =>
    MiniSchema.parse(File('schema/$name').readAsStringSync());

final MiniSchema editionSchema = loadSchema('edition.v1.schema.json');

final MiniSchema envelopeSchema = loadSchema('signed-edition.v1.schema.json');

/// A deep copy of decoded JSON, so a test can change it freely.
Object? copyJson(Object? value) => jsonDecode(jsonEncode(value));
