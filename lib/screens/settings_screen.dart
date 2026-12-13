import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'add_playlist_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmDelete(BuildContext context, Playlist p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الاشتراك'),
        content: Text('هل تريد حذف "${p.name}"؟ سيتم حذف المفضلة وسجل المشاهدة الخاص به.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true && context.mounted) await context.read<AppState>().removePlaylist(p.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final title = Theme.of(context).textTheme.titleMedium;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _AccountCard(key: ValueKey(s.activeId)),
        const SizedBox(height: 20),
        Text('الاشتراكات', style: title),
        const SizedBox(height: 8),
        for (final p in s.playlists)
          Card(
            color: kCardColor,
            child: ListTile(
              leading: Icon(
                p.id == s.activeId ? Icons.radio_button_checked : Icons.radio_button_off,
                color: p.id == s.activeId ? Theme.of(context).colorScheme.primary : null,
              ),
              title: Text(p.name),
              subtitle: Text(
                p.managed
                    ? 'تفعيل نوفا سات • ${p.phone}'
                    : (p.type == PlaylistType.xtream ? 'Xtream • ${p.username}' : 'M3U'),
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.start,
              ),
              onTap: () => s.setActive(p.id),
              trailing: IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _confirmDelete(context, p),
              ),
            ),
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AddPlaylistScreen()),
          ),
          icon: const Icon(Icons.add),
          label: const Text('إضافة اشتراك جديد'),
        ),
        const SizedBox(height: 24),
        Text('صيغة البث المباشر', style: title),
        const SizedBox(height: 4),
        const Text('لو قناة بتقطع أو مش بتشتغل جرّب الصيغة التانية',
            style: TextStyle(color: Colors.white54, fontSize: 13)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'ts', label: Text('TS'), icon: Icon(Icons.bolt)),
            ButtonSegment(value: 'm3u8', label: Text('HLS'), icon: Icon(Icons.waves)),
          ],
          selected: {s.liveFormat},
          onSelectionChanged: (v) => s.setLiveFormat(v.first),
        ),
        const SizedBox(height: 16),
        Card(
          color: kCardColor,
          child: ListTile(
            leading: const Icon(Icons.refresh),
            title: const Text('تحديث المحتوى'),
            subtitle: const Text('إعادة تحميل القنوات والأفلام والمسلسلات من السيرفر'),
            onTap: () {
              s.refreshContent();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم تحديث المحتوى')),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
        Card(
          color: kCardColor,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(kStoreName, style: title),
                const SizedBox(height: 4),
                const Text(kStoreAddress, style: TextStyle(color: Colors.white60)),
                const SizedBox(height: 4),
                const Text('تطوير وبرمجة: $kDeveloperName',
                    style: TextStyle(color: Colors.white60)),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: () => launchUrl(
                    Uri.parse('https://wa.me/$kStoreWhatsApp'),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.chat),
                  label: const Text('اشتراك أو تجديد عبر واتساب'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Center(
          child: Text('$kAppName  v$kAppVersion\n© جميع الحقوق محفوظة لـ $kStoreName',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, height: 1.6)),
        ),
      ],
    );
  }
}

class _AccountCard extends StatefulWidget {
  const _AccountCard({super.key});

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  Future<AccountInfo?>? _future;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    if (s.active?.type == PlaylistType.xtream) _future = s.source?.accountInfo();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.read<AppState>().active;
    if (p == null) return const SizedBox.shrink();
    return Card(
      color: kCardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.account_circle_outlined, size: 28),
                const SizedBox(width: 10),
                Expanded(child: Text(p.name, style: Theme.of(context).textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 10),
            if (_future == null)
              const Text('قائمة تشغيل M3U', style: TextStyle(color: Colors.white60))
            else
              FutureBuilder<AccountInfo?>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snap.hasError) {
                    return Text(errText(snap.error),
                        style: const TextStyle(color: Colors.redAccent));
                  }
                  final a = snap.data;
                  if (a == null) return const SizedBox.shrink();
                  final exp = a.expDate;
                  final expired = exp != null && exp.isBefore(DateTime.now());
                  final days = exp?.difference(DateTime.now()).inDays;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _row('الحالة', a.isTrial ? '${a.status} (تجريبي)' : a.status),
                      _row(
                        'ينتهي في',
                        exp == null ? 'غير محدد' : '${fmtDate(exp)}  (${expired ? 'منتهي' : 'باقي $days يوم'})',
                        color: expired
                            ? Colors.redAccent
                            : (days != null && days <= 7 ? Colors.orangeAccent : null),
                      ),
                      if (a.maxConnections != null)
                        _row('الأجهزة', '${a.activeConnections ?? 0} من ${a.maxConnections}'),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(width: 90, child: Text(k, style: const TextStyle(color: Colors.white54))),
            Expanded(child: Text(v, style: TextStyle(color: color))),
          ],
        ),
      );
}
