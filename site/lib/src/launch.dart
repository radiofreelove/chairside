/// Launch switches for readchairside.com.
///
/// Two things are turned on separately: the app's App Store listing and the
/// source repository. While a value is null, the site says nothing that
/// depends on it. When the owner says the moment has come, set the value in
/// [currentLaunch], build and deploy. The site tests check every launch state.
/// See docs/website.md, "Launch switches".
library;

/// What is public so far.
final class Launch {
  const Launch({
    this.appStoreId,
    this.preOrder = false,
    this.sourceRepositoryUrl,
  });

  /// The app's Apple ID from App Store Connect (App Information, Apple ID),
  /// digits only, or null before the listing exists.
  ///
  /// When set, every page carries the Smart App Banner meta tag and the home
  /// and support pages link to the listing.
  final String? appStoreId;

  /// Whether the listing is a pre-order (approved, with a release date still
  /// ahead). Only meaningful with [appStoreId].
  final bool preOrder;

  /// The public source repository, or null before it is linked.
  ///
  /// When set, the about page and the footer link to it.
  final String? sourceRepositoryUrl;

  /// What links to the listing say, following Apple's wording for its
  /// badges.
  String get appStoreCallToAction =>
      preOrder ? 'Pre-order on the App Store' : 'Download on the App Store';

  /// The United States App Store product page, or null.
  String? get appStoreUrl {
    final id = appStoreId;
    return id == null ? null : 'https://apps.apple.com/us/app/id$id';
  }
}

/// The state the live site is built with.
const currentLaunch = Launch(
  sourceRepositoryUrl: 'https://github.com/radiofreelove/chairside',
);
