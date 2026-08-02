import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'install_prompt/install_prompt.dart';

/// A small dismissible banner inviting the user to install Vobe to their
/// home screen / app list. Shows up automatically (on web only) once the
/// browser signals the app is installable, and disappears once the user
/// installs it or dismisses the banner.
///
/// Drop this near the root of the widget tree (see [VobeApp]'s `builder`)
/// so it can appear over any screen as soon as the app becomes installable.
class InstallAppBanner extends StatefulWidget {
  const InstallAppBanner({super.key});

  @override
  State<InstallAppBanner> createState() => _InstallAppBannerState();
}

class _InstallAppBannerState extends State<InstallAppBanner> {
  bool _visible = false;
  bool _dismissed = false;
  bool _installing = false;

  @override
  void initState() {
    super.initState();
    InstallPromptService.init();
    _visible = InstallPromptService.isAvailable &&
        !InstallPromptService.isRunningStandalone;
    InstallPromptService.onAvailabilityChanged.listen((available) {
      if (!mounted) return;
      setState(() => _visible = available);
    });
  }

  Future<void> _install() async {
    setState(() => _installing = true);
    final outcome = await InstallPromptService.promptInstall();
    if (!mounted) return;
    setState(() {
      _installing = false;
      // Whatever the outcome, the deferred prompt is now spent — Chrome
      // won't show it again until it decides to re-offer it later.
      if (outcome != 'unavailable') _visible = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible || _dismissed) return const SizedBox.shrink();
    final palette = context.palette;

    return SafeArea(
      bottom: false,
      child: Material(
        color: Colors.transparent,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primaryPurple, AppColors.accentPurple],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.15),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Install Vobe',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Add it to your home screen for quick access.',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _installing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : TextButton(
                      onPressed: _install,
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primaryPurple,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Install', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
              IconButton(
                onPressed: () => setState(() => _dismissed = true),
                icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                splashRadius: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
