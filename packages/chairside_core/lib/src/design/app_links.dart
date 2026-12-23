/// Every web address that the app and the website share.
abstract final class AppLinks {
  /// The website.
  static const site = 'https://readchairside.com';

  /// The one file that the app downloads.
  static const editionUrl = '$site/edition/v1/latest.json';

  /// How stories are made.
  static const methodUrl = '$site/editorial-standards';

  /// Published corrections and retractions.
  static const correctionsUrl = '$site/corrections';

  /// The privacy policy.
  static const privacyUrl = '$site/privacy';

  /// Where readers report an error.
  static const reportEmail = 'editorial@readchairside.com';
}
