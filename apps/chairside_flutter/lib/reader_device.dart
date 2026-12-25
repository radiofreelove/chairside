/// What the app asks the device to do outside its own window.
abstract interface class ReaderDevice {
  /// Offers [text] to other apps.
  void share(String text);

  /// Prints a complete HTML page.
  void printPage(String html);

  /// Opens a web page or a new email outside the app.
  void openLink(String url);

  /// Reads [lines] aloud, one breath each, and calls [whenDone] at the end.
  void speak(List<String> lines, {required void Function() whenDone});

  /// Pauses reading aloud at a word boundary.
  void pauseSpeaking();

  /// Resumes reading aloud from where it paused.
  void resumeSpeaking();

  /// Stops reading aloud.
  void stopSpeaking();
}
