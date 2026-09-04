import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        context.go('/');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background(context),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // The real mark, not the placeholder bubble glyph. It carries its
            // own gradient, so boxing it inside the brand blue square the way
            // the placeholder was would put two competing gradients on top of
            // each other. It sits directly on the canvas with a soft glow.
            Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryColor.withValues(alpha: 0.28),
                    blurRadius: 44,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Image.asset(
                'assets/icons/konvo_mark.png',
                width: 132,
                height: 132,
                filterQuality: FilterQuality.high,
              ),
            ).animate().fadeIn(duration: 800.ms).scale(curve: Curves.easeOutBack),
            const SizedBox(height: 24),
            Text(
              'Konvo',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: AppTheme.primaryColor,
                letterSpacing: -1,
              ),
            ).animate().fadeIn(delay: 400.ms, duration: 800.ms).slideY(begin: 0.2),
          ],
        ),
      ),
    );
  }
}
