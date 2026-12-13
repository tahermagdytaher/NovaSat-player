import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'player_screen.dart';

class SeriesDetailsScreen extends StatefulWidget {
  const SeriesDetailsScreen({super.key, required this.item});
  final MediaItem item;

  @override
  State<SeriesDetailsScreen> createState() => _SeriesDetailsScreenState();
}

class _SeriesDetailsScreenState extends State<SeriesDetailsScreen> {
  late Future<SeriesInfo> _future;
  int? _season;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final src = context.read<AppState>().source;
    _future = src == null ? Future.value(const SeriesInfo()) : src.seriesInfo(widget.item);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final item = widget.item;
    final fav = s.isFav(item);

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
      body: FutureBuilder<SeriesInfo>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) {
            return ErrorView(
              message: errText(snap.error),
              onRetry: () => setState(_load),
            );
          }
          final info = snap.data ?? const SeriesInfo();
          if (info.seasons.isEmpty) {
            return const EmptyView(text: 'لا توجد حلقات متاحة لهذا المسلسل');
          }
          final seasonKeys = info.seasons.keys.toList();
          final season = (_season != null && info.seasons.containsKey(_season))
              ? _season!
              : seasonKeys.first;
          final episodes = info.seasons[season]!;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 110,
                      height: 165,
                      child: Poster(url: info.cover ?? item.icon, icon: Icons.video_library_outlined),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name, style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (info.rating != null) '★ ${info.rating}',
                            if (info.releaseDate != null) info.releaseDate!,
                            if (info.genre != null) info.genre!,
                            '${info.seasons.length} موسم',
                          ].join('  •  '),
                          style: const TextStyle(color: Colors.white60),
                        ),
                        if (info.plot != null) ...[
                          const SizedBox(height: 8),
                          Text(info.plot!,
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(height: 1.5, color: Colors.white70)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: seasonKeys.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final k = seasonKeys[i];
                    return ChoiceChip(
                      label: Text('الموسم $k'),
                      selected: k == season,
                      onSelected: (_) => setState(() => _season = k),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < episodes.length; i++)
                _EpisodeTile(
                  episode: episodes[i],
                  progress: s.progress(episodes[i].key)?.progress,
                  autofocus: i == 0,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => PlayerScreen.episode(
                      series: item,
                      episodes: episodes,
                      index: i,
                    ),
                  )),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    required this.episode,
    required this.onTap,
    this.progress,
    this.autofocus = false,
  });

  final Episode episode;
  final VoidCallback onTap;
  final double? progress;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return Card(
      color: kCardColor,
      margin: const EdgeInsets.symmetric(vertical: 5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        autofocus: autofocus,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 128,
                  height: 72,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Poster(url: episode.image, icon: Icons.play_circle_outline),
                      const Center(
                        child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 30),
                      ),
                      if (p != null && p > 0)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: LinearProgressIndicator(
                            value: p.clamp(0.0, 1.0).toDouble(),
                            minHeight: 3,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('الحلقة ${episode.number}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(episode.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    if (episode.duration != null)
                      Text(episode.duration!,
                          style: const TextStyle(color: Colors.white38, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
