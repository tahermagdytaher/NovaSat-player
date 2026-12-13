import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models.dart';
import '../screens/movie_details_screen.dart';
import '../screens/player_screen.dart';
import '../screens/series_details_screen.dart';
import '../state/app_state.dart';

const kCardColor = Color(0xFF131C2E);
const kPlaceholderColor = Color(0xFF18233A);

String two(int n) => n.toString().padLeft(2, '0');

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

String fmtDate(DateTime d) => '${d.year}/${two(d.month)}/${two(d.day)}';

String hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

InputDecoration inputDeco(String label, {String? hint, IconData? icon, Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon),
      suffixIcon: suffix,
      filled: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );

class Poster extends StatelessWidget {
  const Poster({super.key, required this.url, this.fit = BoxFit.cover, this.icon = Icons.tv});

  final String? url;
  final BoxFit fit;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ph = Container(
      color: kPlaceholderColor,
      alignment: Alignment.center,
      child: Icon(icon, size: 36, color: Colors.white24),
    );
    final u = url;
    if (u == null || !u.startsWith('http')) return ph;
    return CachedNetworkImage(
      imageUrl: u,
      fit: fit,
      memCacheWidth: 400,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, __) => ph,
      errorWidget: (_, __, ___) => ph,
    );
  }
}

/// أيقونة القسم: تجرب الصور المرشحة واحدة ورا التانية لو فيه صورة بايظة
class CategoryLogo extends StatelessWidget {
  const CategoryLogo({
    super.key,
    required this.icons,
    this.size = 40,
    this.fallback = Icons.folder_outlined,
    this.cover = false,
  });

  final List<String> icons;
  final double size;
  final IconData fallback;

  /// true للبوسترات (أفلام/مسلسلات)، false للوجوهات القنوات
  final bool cover;

  Widget _img(int i, Widget ph) {
    if (i >= icons.length) return ph;
    return CachedNetworkImage(
      imageUrl: icons[i],
      fit: cover ? BoxFit.cover : BoxFit.contain,
      width: double.infinity,
      height: double.infinity,
      memCacheWidth: 220,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, __) => ph,
      errorWidget: (_, __, ___) => _img(i + 1, ph),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ph = Center(child: Icon(fallback, size: size * 0.5, color: Colors.white38));
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      padding: (cover || icons.isEmpty) ? EdgeInsets.zero : EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        color: const Color(0xFF1C2842),
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      child: _img(0, ph),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, size: 56, color: Colors.white38),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  autofocus: true,
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ],
          ),
        ),
      );
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.text, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: Colors.white30),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
            ],
          ),
        ),
      );
}

/// يفتح العنصر حسب نوعه: قناة → مشغل، فيلم → تفاصيل، مسلسل → حلقات
void openItem(BuildContext context, MediaItem item, {List<MediaItem>? siblings}) {
  Widget page;
  switch (item.type) {
    case ContentType.live:
      final list = (siblings == null || siblings.isEmpty) ? [item] : siblings;
      final idx = list.indexWhere((e) => e.key == item.key);
      page = idx < 0
          ? PlayerScreen.live(channels: [item], index: 0)
          : PlayerScreen.live(channels: list, index: idx);
      break;
    case ContentType.movie:
      page = item.url != null ? PlayerScreen.movie(item) : MovieDetailsScreen(item: item);
      break;
    case ContentType.series:
      page = item.url != null ? PlayerScreen.movie(item) : SeriesDetailsScreen(item: item);
      break;
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

Future<void> toggleFavorite(BuildContext context, MediaItem item) async {
  final s = context.read<AppState>();
  final was = s.isFav(item);
  await s.toggleFav(item);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(was ? 'تمت الإزالة من المفضلة' : 'تمت الإضافة إلى المفضلة'),
      duration: const Duration(seconds: 1),
    ));
}

/// سطر الملكية: نوفا سات العريش • تطوير د. طاهر مجدي
class BrandLine extends StatelessWidget {
  const BrandLine({super.key});

  @override
  Widget build(BuildContext context) => const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(kStoreName,
              style: TextStyle(color: Color(0xFFFF9E26), fontWeight: FontWeight.w600)),
          SizedBox(height: 2),
          Text('تطوير وبرمجة: $kDeveloperName',
              style: TextStyle(color: Colors.white54, fontSize: 12.5)),
        ],
      );
}
