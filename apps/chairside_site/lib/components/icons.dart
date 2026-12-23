import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// Line icons as inline drawings.
extension DrawnIcon on LineIcon {
  /// Draws the icon. [classes] can hide or show it with its label.
  Component draw({String? classes}) => svg(
    classes: ['icon', ?classes].join(' '),
    viewBox: '0 0 24 24',
    attributes: const {
      'width': '24',
      'height': '24',
      'aria-hidden': 'true',
      'focusable': 'false',
    },
    [
      Component.element(tag: 'path', attributes: {'d': this.path}),
    ],
  );
}
