import 'package:jaspr/jaspr.dart';

import '../html.dart';
import '../launch.dart';

/// Served with status 404 for any path that does not exist.
Component notFoundPage(Launch _) => wrap([
  el(
    'div',
    cls: 'page-head prose',
    children: [
      h1("This page isn't here"),
      p('It may have moved, or the link may have a typo.', cls: 'lead'),
      pp([link('Go to the Chairside home page', '/')]),
    ],
  ),
]);
