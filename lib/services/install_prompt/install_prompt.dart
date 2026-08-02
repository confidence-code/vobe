// Picks the right implementation at compile time: the real browser-backed
// one on web, a no-op stub everywhere else (Android/iOS/desktop).
export 'install_prompt_stub.dart'
    if (dart.library.html) 'install_prompt_web.dart';
