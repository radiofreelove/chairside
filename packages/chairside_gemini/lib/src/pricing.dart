import 'usage.dart';

/// List price for one model, in US dollars per million tokens.
///
/// A price per million tokens in dollars equals a price per token in
/// micro-dollars, which is how [PriceTable.costMicros] uses it.
final class ModelPrice {
  const ModelPrice({
    required this.inputUsdPerMillion,
    required this.outputUsdPerMillion,
  }) : assert(inputUsdPerMillion >= 0),
       assert(outputUsdPerMillion >= 0);

  factory ModelPrice.fromJson(
    Map<String, Object?> json, {
    required String name,
  }) {
    return ModelPrice(
      inputUsdPerMillion: _price(json, 'input_usd_per_million', name),
      outputUsdPerMillion: _price(json, 'output_usd_per_million', name),
    );
  }

  final double inputUsdPerMillion;
  final double outputUsdPerMillion;

  int get _inputMicrosScaled => (inputUsdPerMillion * 1000000).round();
  int get _outputMicrosScaled => (outputUsdPerMillion * 1000000).round();

  static double _price(Map<String, Object?> json, String key, String name) {
    final value = json[key];
    if (value is num && value >= 0 && value.isFinite) {
      return value.toDouble();
    }
    throw FormatException('$name.$key must be a non-negative number');
  }
}

/// Model prices loaded from `config/gemini_models.json`.
///
/// Estimates are deliberately conservative: cached prompt tokens are billed
/// at the full input price, results are rounded up, and a model missing from
/// the table is priced at [fallback], which should be the most expensive tier
/// the project might use.
final class PriceTable {
  PriceTable({
    required Map<String, ModelPrice> models,
    required this.fallback,
    required this.batchDiscount,
    required this.checkedOn,
    required this.verified,
  }) : _models = Map.unmodifiable(models) {
    if (batchDiscount < 0 || batchDiscount >= 1) {
      throw ArgumentError.value(
        batchDiscount,
        'batchDiscount',
        'must be in [0, 1)',
      );
    }
  }

  factory PriceTable.fromJson(Map<String, Object?> json) {
    final pricing = json['pricing'];
    if (pricing is! Map<String, Object?>) {
      throw const FormatException('pricing must be an object');
    }
    final rawModels = pricing['models'];
    if (rawModels is! Map<String, Object?>) {
      throw const FormatException('pricing.models must be an object');
    }
    final models = <String, ModelPrice>{};
    for (final MapEntry(:key, :value) in rawModels.entries) {
      if (value is! Map<String, Object?>) {
        throw FormatException('pricing.models.$key must be an object');
      }
      models[key] = ModelPrice.fromJson(value, name: 'pricing.models.$key');
    }
    final rawFallback = pricing['fallback'];
    if (rawFallback is! Map<String, Object?>) {
      throw const FormatException('pricing.fallback must be an object');
    }
    final discount = pricing['batch_discount'];
    final checkedOn = pricing['checked_on'];
    final verified = pricing['verified'];
    if (discount is! num) {
      throw const FormatException('pricing.batch_discount must be a number');
    }
    if (checkedOn is! String || checkedOn.isEmpty) {
      throw const FormatException('pricing.checked_on must be a date string');
    }
    if (verified is! bool) {
      throw const FormatException('pricing.verified must be true or false');
    }
    return PriceTable(
      models: models,
      fallback: ModelPrice.fromJson(rawFallback, name: 'pricing.fallback'),
      batchDiscount: discount.toDouble(),
      checkedOn: checkedOn,
      verified: verified,
    );
  }

  static const int _scale = 1000000;
  static final BigInt _scaleBig = BigInt.from(_scale);
  static final BigInt _batchDenom = _scaleBig * _scaleBig;

  final Map<String, ModelPrice> _models;

  /// Price used for any model not listed in the table.
  final ModelPrice fallback;

  /// Fraction taken off list price for Batch API calls, for example 0.5.
  final double batchDiscount;

  /// The date the figures were last compared with Google's pricing page.
  final String checkedOn;

  /// Whether the figures were read directly from Google's pricing page.
  final bool verified;

  /// Model IDs with their own price entry.
  Iterable<String> get models => _models.keys;

  /// Whether [model] has its own price entry.
  bool knows(String model) => _models.containsKey(_normalize(model));

  /// The price for [model], or [fallback] when it is not listed.
  ModelPrice priceFor(String model) => _models[_normalize(model)] ?? fallback;

  /// Estimated cost of [usage] on [model], in micro-dollars, rounded up using
  /// exact integer rational arithmetic. When [model] is an unlisted alias and
  /// [modelVersion] has a known entry, uses [modelVersion] before [fallback].
  int costMicros(
    String model,
    TokenUsage usage, {
    bool batch = false,
    String? modelVersion,
  }) {
    final price = knows(model)
        ? priceFor(model)
        : (modelVersion != null && knows(modelVersion)
              ? priceFor(modelVersion)
              : fallback);
    final listScaled =
        BigInt.from(usage.promptTokens) *
            BigInt.from(price._inputMicrosScaled) +
        BigInt.from(usage.billedOutputTokens) *
            BigInt.from(price._outputMicrosScaled);
    if (!batch) {
      final rounded = (listScaled + _scaleBig - BigInt.one) ~/ _scaleBig;
      return rounded.toInt();
    }
    final factorScaled = BigInt.from(((1 - batchDiscount) * _scale).round());
    final numerator = listScaled * factorScaled;
    final rounded = (numerator + _batchDenom - BigInt.one) ~/ _batchDenom;
    return rounded.toInt();
  }

  static String _normalize(String model) =>
      model.startsWith('models/') ? model.substring('models/'.length) : model;
}
