import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'config/supabase_config.dart';
import 'theme/app_theme.dart';
import 'services/theme_controller.dart';
import 'screens/splash_screen.dart';
import 'screens/home/create_post_screen.dart';
import 'screens/auth/login_screen.dart';
import 'widgets/install_app_banner.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  final themeController = ThemeController();
  await themeController.load();

  runApp(
    ChangeNotifierProvider.value(
      value: themeController,
      child: const VobeApp(),
    ),
  );
}

class VobeApp extends StatefulWidget {
  const VobeApp({super.key});

  @override
  State<VobeApp> createState() => _VobeAppState();
}

class _VobeAppState extends State<VobeApp> {
  StreamSubscription<List<SharedMediaFile>>? _shareSub;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _initShareListener();
    _initAuthListener();
  }

  /// Safety net beyond individual screens catching "JWT expired" errors:
  /// if Supabase's own background token refresh ever fails outright, it
  /// emits a signedOut event — catch that here and bounce to login with a
  /// clear message, from wherever the user happens to be in the app.
  void _initAuthListener() {
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedOut) {
        final nav = navigatorKey.currentState;
        if (nav == null) return;
        nav.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    });
  }

  /// Lets other apps (Gallery, Camera, WhatsApp, etc.) share a photo or
  /// video directly into Vobe, which opens the create-post screen with
  /// that media pre-loaded — the "share to Vobe" flow.
  void _initShareListener() {
    // App already running in the background and receives a share.
    _shareSub = ReceiveSharingIntent.instance.getMediaStream().listen((files) {
      _handleSharedFiles(files);
    }, onError: (err) => debugPrint('Share intent stream error: $err'));

    // App was launched cold, directly from a share action.
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      if (files.isNotEmpty) _handleSharedFiles(files);
    });
  }

  void _handleSharedFiles(List<SharedMediaFile> files) {
    if (files.isEmpty) return;
    // Only care about the first image/video for now — Vobe posts are
    // single-media. Ignore shared text/other file types.
    final media = files.firstWhere(
      (f) => f.type == SharedMediaType.image || f.type == SharedMediaType.video,
      orElse: () => files.first,
    );
    if (media.type != SharedMediaType.image && media.type != SharedMediaType.video) return;

    // Only act if someone is actually logged in — otherwise there's
    // nowhere sensible to post to yet.
    if (Supabase.instance.client.auth.currentUser == null) return;

    navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => CreatePostScreen(
          sharedFilePath: media.path,
          sharedIsVideo: media.type == SharedMediaType.video,
        ),
      ),
    );
    ReceiveSharingIntent.instance.reset();
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeController = context.watch<ThemeController>();
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Vobe',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeController.themeMode,
      home: const SplashScreen(),
      builder: (context, child) {
        // On wide screens (web/desktop) keep the feed at a phone-like width
        // instead of stretching content edge-to-edge.
        final palette = context.palette;
        return Container(
          color: palette.tint.withOpacity(0.3),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Material(
                color: palette.card,
                child: Stack(
                  children: [
                    child ?? const SizedBox.shrink(),
                    const Align(
                      alignment: Alignment.topCenter,
                      child: InstallAppBanner(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
