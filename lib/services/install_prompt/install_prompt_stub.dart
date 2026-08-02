// Non-web fallback: on Android/iOS/desktop there's no browser install
// prompt, so every hook here is a harmless no-op. This file is swapped in
// by install_prompt.dart's conditional export whenever dart:html isn't
// available.
import 'dart:async';

class InstallPromptService {
  static void init() {}

  static bool get isAvailable => false;

  static bool get isRunningStandalone => false;

  static Stream<bool> get onAvailabilityChanged => const Stream<bool>.empty();

  static Future<String> promptInstall() async => 'unavailable';
}
