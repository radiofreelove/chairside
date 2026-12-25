/// Matches titles that mark a record as commentary, opinion, editorial,
/// correspondence, reply, response, or a letter to the editor.
final commentaryTitlePattern = RegExp(
  r'^\W*(?:commentary|editorial|viewpoint|perspective|opinion|comment|'
  r'correspondence)\s*:|'
  r'^\W*(?:(?:invited )?comment(?:s|ary)?|correspondence) on\b|'
  r'^\W*(?:(?:author )?reply (?:to|from)\b|authors?.? reply\b|in reply\b|'
  r'response to\b|re:)|'
  r'\bletter to the editor\b',
  caseSensitive: false,
);
