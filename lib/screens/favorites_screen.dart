import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';
import 'player_screen.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cw = s.continueWatching;
    final sections = {for (final t in ContentType.values) t: s.favorites(t)};
    final empty = cw.isEmpty && sections.values.every((l) => l.isEmpty);

    if (empty) {
      return const EmptyView(
        icon: Icons.star_border_rounded,
        text: 'المفضلة فاضية\nاضغط مطولاً على أي قناة أو فيلم أو مسلسل لإضافته هنا',
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        if (cw.isNotEmpty)
          _Section(
            title: 'تابع المشاهدة',
            height: 230,
            children: [
              for (final h in cw)
                SizedBox(
                  width: 130,
                  child: MediaCard(
                    item: MediaItem(
                      id: h.key,
                      name: h.title,
                      type: ContentType.movie,
                      icon: h.image,
                    ),
                    progress: h.progress,
                    onTap: () {
                      final ep = h.episode;
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ep == null
                            ? PlayerScreen.movie(h.item)
                            : PlayerScreen.episode(series: h.item, episodes: [ep], index: 0),
                      ));
                    },
                    onLongPress: () => s.removeHistory(h.key),
                  ),
                ),
            ],
          ),
        for (final t in ContentType.values)
          if (sections[t]!.isNotEmpty)
            _Section(
              title: t.label,
              height: t == ContentType.live ? 160 : 230,
              children: [
                for (final it in sections[t]!)
                  SizedBox(
                    width: t == ContentType.live ? 140 : 130,
                    child: MediaCard(
                      item: it,
                      isFav: true,
                      onTap: () => openItem(context, it, siblings: sections[t]),
                      onLongPress: () => toggleFavorite(context, it),
                    ),
                  ),
              ],
            ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.height, required this.children});
  final String title;
  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          SizedBox(
            height: height,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              scrollDirection: Axis.horizontal,
              itemCount: children.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => children[i],
            ),
          ),
        ],
      );
}
