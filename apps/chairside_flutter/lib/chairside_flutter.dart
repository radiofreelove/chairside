/// The design twin of the Chairside iOS app.
///
/// It runs the shared reader logic of `chairside_core` under the same design
/// tokens as the iOS app, so the design can be seen and tested on Linux. It is
/// never shipped to a store.
library;

export 'generated/design_tokens.g.dart';
export 'reader_controller.dart';
export 'reader_device.dart';
export 'theme/reader_theme.dart';
export 'theme/whole_words.dart';
export 'ui/chairside_twin.dart';
export 'ui/dock.dart';
export 'ui/edition_screen.dart';
export 'ui/focus_ring.dart';
export 'ui/line_drawing.dart';
export 'ui/masthead.dart';
export 'ui/panes.dart';
export 'ui/pressable.dart';
export 'ui/question_field.dart';
export 'ui/reader_sheet.dart';
export 'ui/story_sheet.dart';
