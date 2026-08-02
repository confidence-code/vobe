// Web implementation: bridges to the `beforeinstallprompt` handling set up
// in web/index.html, so the rest of the app can just ask "can we install?"
// and "show the prompt" without touching JS interop directly.
import 'dart:async';
import 'dart:html' as html;
import 'dart:js_util' as js_util;

class InstallPromptService {
  static final StreamController<bool> _availabilityController =
      StreamController<bool>.broadcast();
  static bool _initialized = false;

  /// Starts listening for install-availability changes. Safe to call
  /// multiple times — only wires up listeners once.
  static void init() {
    if (_initialized) return;
    _initialized = true;

    html.window.addEventListener('vobe-install-available', (_) {
      _availabilityController.add(true);
    });
    html.window.addEventListener('vobe-install-completed', (_) {
      _availabilityController.add(false);
    });
  }

  /// Whether the browser currently has a deferred install prompt ready.
  static bool get isAvailable {
    try {
      return js_util.callMethod(html.window, 'vobeIsInstallAvailable', [])
          as bool;
    } catch (_) {
      return false;
    }
  }

  /// Whether the app is already running installed (standalone display mode).
  static bool get isRunningStandalone {
    try {
      return js_util.callMethod(html.window, 'vobeIsRunningStandalone', [])
          as bool;
    } catch (_) {
      return false;
    }
  }

  static Stream<bool> get onAvailabilityChanged =>
      _availabilityController.stream;

  /// Shows the native "Install app?" prompt. Resolves to 'accepted',
  /// 'dismissed', or 'unavailable' if there was no prompt to show.
  static Future<String> promptInstall() async {
    try {
      final result = await js_util
          .promiseToFuture(js_util.callMethod(html.window, 'vobeShowInstallPrompt', []));
      return result as String? ?? 'unavailable';
    } catch (_) {
      return 'unavailable';
    }
  }
}
