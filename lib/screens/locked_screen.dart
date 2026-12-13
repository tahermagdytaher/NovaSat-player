import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// تظهر لما الاشتراك يكون موقوف أو منتهي أو الكود اتلغى
class LockedScreen extends StatefulWidget {
  const LockedScreen({super.key, required this.message});
  final String message;

  @override
  State<LockedScreen> createState() => _LockedScreenState();
}

class _LockedScreenState extends State<LockedScreen> {
  bool _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    await context.read<AppState>().revalidate();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _newCode() async {
    final s = context.read<AppState>();
    final p = s.active;
    if (p != null) await s.removePlaylist(p.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  Image.asset('assets/icon.png', width: 80, height: 80),
                  const SizedBox(height: 24),
                  const Icon(Icons.lock_clock_rounded, size: 52, color: Colors.orangeAccent),
                  const SizedBox(height: 14),
                  Text(widget.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 17, height: 1.6)),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      autofocus: true,
                      onPressed: () => launchUrl(
                        Uri.parse('https://wa.me/$kStoreWhatsApp'),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.chat),
                      label: const Text('تجديد الاشتراك عبر واتساب'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _retry,
                      icon: _busy
                          ? const SizedBox(
                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh),
                      label: const Text('جددت بالفعل — تحقق مرة أخرى'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _newCode,
                    child: const Text('تفعيل بكود جديد'),
                  ),
                  const SizedBox(height: 28),
                  const BrandLine(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
