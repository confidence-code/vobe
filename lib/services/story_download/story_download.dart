// Picks the right implementation at compile time: browser file-download on
// web, native gallery-save (via the `gal` package) everywhere else.
export 'story_download_stub.dart' if (dart.library.html) 'story_download_web.dart';
