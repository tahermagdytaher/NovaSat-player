import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'common.dart';

/// كارت قناة/فيلم/مسلسل — يكبر ويظهر له إطار عند التركيز بالريموت (Android TV)
class MediaCard extends StatefulWidget {
  const MediaCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.isFav = false,
    this.progress,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool isFav;
  final double? progress;

  @override
  State<MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends State<MediaCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final live = item.type == ContentType.live;
    final primary = Theme.of(context).colorScheme.primary;
    final p = widget.progress;

    return AnimatedScale(
      scale: _focused ? 1.06 : 1.0,
      duration: const Duration(milliseconds: 150),
      child: Material(
        color: kCardColor,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onFocusChange: (f) => setState(() => _focused = f),
          child: Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _focused ? primary : Colors.transparent,
                width: 3,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: live
                            ? Padding(
                                padding: const EdgeInsets.all(12),
                                child: Poster(url: item.icon, fit: BoxFit.contain, icon: Icons.live_tv),
                              )
                            : Poster(url: item.icon, icon: Icons.movie_outlined),
                      ),
                      if (widget.isFav)
                        const PositionedDirectional(
                          top: 6,
                          start: 6,
                          child: Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                        ),
                      if (item.rating != null && !live)
                        PositionedDirectional(
                          top: 6,
                          end: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withAlpha(170),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('★ ${item.rating}',
                                style: const TextStyle(fontSize: 11, color: Colors.amber)),
                          ),
                        ),
                      if (p != null && p > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: p.clamp(0.0, 1.0).toDouble(),
                            minHeight: 3,
                            backgroundColor: Colors.black45,
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12.5, height: 1.25),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MediaGrid extends StatelessWidget {
  const MediaGrid({super.key, required this.items});

  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final live = items.isNotEmpty && items.first.type == ContentType.live;
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: live ? 150 : 150,
        childAspectRatio: live ? 0.92 : 0.58,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final it = items[i];
        return MediaCard(
          item: it,
          isFav: s.isFav(it),
          progress: live ? null : s.progress(it.key)?.progress,
          onTap: () => openItem(context, it, siblings: items),
          onLongPress: () => toggleFavorite(context, it),
        );
      },
    );
  }
}
