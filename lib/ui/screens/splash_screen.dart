import 'dart:async';
import 'package:flutter/material.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/ui/screens/main_shell.dart';

class SplashScreen extends StatefulWidget {
  final Duration displayDuration;
  final Duration transitionDuration;

  const SplashScreen({
    super.key,
    this.displayDuration = const Duration(milliseconds: 1400),
    this.transitionDuration = const Duration(milliseconds: 450),
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _opacity;
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _opacity = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();

    _navTimer = Timer(widget.displayDuration, _goHome);
  }

  void _goHome() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: widget.transitionDuration,
        pageBuilder: (_, _, _) => const MainShell(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: animation,
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0E1411) : const Color(0xFFF6F2E9);
    final inkColor = isDark ? const Color(0xFFF0F2ED) : const Color(0xFF1D2621);
    AppColors.syncBrightness(Theme.of(context).brightness);

    return Scaffold(
      backgroundColor: bgColor,
      body: Center(
        child: FadeTransition(
          opacity: _opacity,
          child: FractionallySizedBox(
            widthFactor: 0.62,
            child: Image.asset(
              'assets/images/basmala_splash.png',
              color: inkColor,
              fit: BoxFit.contain,
              semanticLabel: 'بسم الله الرحمن الرحيم',
            ),
          ),
        ),
      ),
    );
  }
}
