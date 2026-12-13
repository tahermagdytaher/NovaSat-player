import 'package:flutter/material.dart';

import '../config.dart';

/// شاشة البداية: لوجو + اسم المحل + اسم المطور
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next});
  final Widget next;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();
  bool _done = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 2000), () {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.next;
    final fade = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F2350), Color(0xFF0A101C)],
          ),
        ),
        child: SafeArea(
          child: FadeTransition(
            opacity: fade,
            child: Column(
              children: [
                const Spacer(flex: 3),
                ScaleTransition(
                  scale: Tween(begin: 0.8, end: 1.0).animate(fade),
                  child: Image.asset('assets/icon.png', width: 120, height: 120),
                ),
                const SizedBox(height: 20),
                const Text(kAppName,
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, letterSpacing: 1)),
                const SizedBox(height: 6),
                const Text(kStoreName,
                    style: TextStyle(fontSize: 18, color: Color(0xFFFF9E26), fontWeight: FontWeight.w600)),
                const Spacer(flex: 3),
                const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const Spacer(),
                const Text('تطوير وبرمجة', style: TextStyle(color: Colors.white54, fontSize: 13)),
                const SizedBox(height: 2),
                const Text(kDeveloperName,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
