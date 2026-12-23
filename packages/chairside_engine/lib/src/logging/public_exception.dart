/// An exception whose text may go into a public log.
///
/// The text never quotes a source, an unpublished card, or a key. Of any
/// other exception, the command line prints only the type.
abstract interface class PublicException implements Exception {}
