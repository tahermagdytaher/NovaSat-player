import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'player_screen.dart';

class MovieDetailsScreen extends StatefulWidget {
  const MovieDetailsScreen({super.key, required this.item});
  final MediaItem item;

  @override
  State<MovieDetailsScreen> createState() => _MovieDetailsScreenState();
}

class _MovieDetailsScreenState extends State<MovieDetailsScreen> {
  late Future<MovieInfo?> _future;

  @override
  void initState() {
    super.initState();
    final src = context.read<AppState>().source;
    _future = src == null ? Future.value(null) : src.movieInfo(widget.item);
  }

  void _play({bool fromStart = false}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PlayerScreen.movie(widget.item, fromStart: fromStart),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final item = widget.item;
    final fav = s.isFav(item);
    final h = s.progress(item.key);
    final canResume = h != null && h.progress > 0.02 && h.progress < 0.95;

    return Scaffold(
      appBar: AppBar(
        title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'المفضلة',
            icon: Icon(fav ? Icons.star_rounded : Icons.star_border_rounded,
                color: fav ? Colors.amber : null),
            onPressed: () => toggleFavorite(context, item),
          ),
        ],
      ),
      body: FutureBuilder<MovieInfo?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          final info = snap.data;
          final poster = ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 2 / 3,
              child: Poster(url: info?.cover ?? item.icon, icon: Icons.movie_outlined),
            ),
          );

          final chips = <String>[
            if ((info?.rating ?? item.rating) != null) '★ ${info?.rating ?? item.rating}',
            if (info?.releaseDate != null) info!.releaseDate!,
            if (info?.duration != null) info!.duration!,
            if (info?.genre != null) info!.genre!,
          ];

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.name, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: chips.map((c) => Chip(label: Text(c))).toList(),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    autofocus: true,
                    onPressed: () => _play(),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(canResume
                        ? 'استئناف من ${fmtDuration(Duration(milliseconds: h!.positionMs))}'
                        : 'تشغيل'),
                  ),
                  if (canResume)
                    OutlinedButton.icon(
                      onPressed: () => _play(fromStart: true),
                      icon: const Icon(Icons.replay),
                      label: const Text('من البداية'),
                    ),
                ],
              ),
              if (info?.plot != null) ...[
                const SizedBox(height: 20),
                Text('القصة', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(info!.plot!, style: const TextStyle(height: 1.6, color: Colors.white70)),
              ],
              if (info?.cast != null) ...[
                const SizedBox(height: 16),
                Text('بطولة: ${info!.cast}', style: const TextStyle(color: Colors.white60)),
              ],
              if (info?.director != null) ...[
                const SizedBox(height: 8),
                Text('إخراج: ${info!.director}', style: const TextStyle(color: Colors.white60)),
              ],
            ],
          );

          return LayoutBuilder(builder: (context, c) {
            if (c.maxWidth >= 700) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 240, child: poster),
                    const SizedBox(width: 24),
                    Expanded(child: details),
                  ],
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(child: SizedBox(width: 200, child: poster)),
                const SizedBox(height: 16),
                details,
              ],
            );
          });
        },
      ),
    );
  }
}
