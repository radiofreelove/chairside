/// Gemini API access for the Chairside back office.
///
/// This library is used only by the editorial pipeline and its tools. The
/// reader app never depends on it and never talks to any AI service.
library;

export 'src/batch.dart';
export 'src/client.dart';
export 'src/model_config.dart';
export 'src/money.dart';
export 'src/pricing.dart';
export 'src/request.dart';
export 'src/response.dart';
export 'src/spend_guard.dart';
export 'src/usage.dart';
