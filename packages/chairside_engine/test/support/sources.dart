import 'dart:io';

import 'package:chairside_core/chairside_core.dart';

import 'repository.dart';

/// The committed source registry.
final SourceRegistry registry = SourceRegistry.parse(
  File('${repositoryRoot()}/config/sources.json').readAsStringSync(),
);

/// A short way to write a date in a test.
CalendarDate day(String date) => CalendarDate.parse(date);
