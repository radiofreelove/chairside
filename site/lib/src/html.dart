import 'package:jaspr/jaspr.dart';

/// Small helpers over [Component.element] so pages read like HTML.
///
/// Pages never set inline `style` attributes or event handlers: the site's
/// content security policy allows neither.
Component el(
  String tag, {
  String? cls,
  String? id,
  Map<String, String> attrs = const {},
  List<Component> children = const [],
}) {
  return Component.element(
    tag: tag,
    classes: cls,
    id: id,
    attributes: attrs.isEmpty ? null : attrs,
    children: children,
  );
}

/// Escaped text.
Component t(String text) => Component.text(text);

Component h1(String text, {String? cls}) =>
    el('h1', cls: cls, children: [t(text)]);

Component h2(String text, {String? id, String? cls}) =>
    el('h2', id: id, cls: cls, children: [t(text)]);

Component h3(String text) => el('h3', children: [t(text)]);

/// A paragraph of plain text.
Component p(String text, {String? cls}) =>
    el('p', cls: cls, children: [t(text)]);

/// A paragraph mixing text and inline components.
Component pp(List<Component> children, {String? cls}) =>
    el('p', cls: cls, children: children);

Component link(String text, String href, {String? cls}) =>
    el('a', cls: cls, attrs: {'href': href}, children: [t(text)]);

Component strong(String text) => el('strong', children: [t(text)]);

/// A bulleted list of plain-text items.
Component ul(List<String> items, {String? cls}) => el(
  'ul',
  cls: cls,
  children: [
    for (final item in items) el('li', children: [t(item)]),
  ],
);

Component section(
  List<Component> children, {
  String? id,
  String? cls,
  String? labelledBy,
}) => el(
  'section',
  id: id,
  cls: cls,
  attrs: {'aria-labelledby': ?labelledBy},
  children: children,
);

Component wrap(List<Component> children, {String? cls}) =>
    el('div', cls: cls == null ? 'wrap' : 'wrap $cls', children: children);
