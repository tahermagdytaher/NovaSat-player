import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models.dart';
import '../state/app_state.dart';
import 'browse_screen.dart';
import 'favorites_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  final Set<int> _visited = {0};

  static const _dests = [
    (Icons.live_tv_outlined, Icons.live_tv, 'مباشر'),
    (Icons.movie_outlined, Icons.movie, 'أفلام'),
    (Icons.video_library_outlined, Icons.video_library, 'مسلسلات'),
    (Icons.star_border_rounded, Icons.star_rounded, 'المفضلة'),
    (Icons.settings_outlined, Icons.settings, 'الإعدادات'),
  ];

  Widget _page(int i) {
    switch (i) {
      case 0:
        return const BrowseScreen(type: ContentType.live);
      case 1:
        return const BrowseScreen(type: ContentType.movie);
      case 2:
        return const BrowseScreen(type: ContentType.series);
      case 3:
        return const FavoritesScreen();
      default:
        return const SettingsScreen();
    }
  }

  void _go(int i) => setState(() {
        _index = i;
        _visited.add(i);
      });

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final wide = MediaQuery.sizeOf(context).width >= 800;

    final body = IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < _dests.length; i++)
          _visited.contains(i) ? _page(i) : const SizedBox.shrink(),
      ],
    );

    final appBar = AppBar(
      titleSpacing: 16,
      title: Row(
        children: [
          Image.asset('assets/icon.png', width: 32, height: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(kAppName, style: TextStyle(fontWeight: FontWeight.bold)),
                Text('$kStoreName  •  ${s.active?.name ?? ''}',
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'بحث',
          icon: const Icon(Icons.search),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => SearchScreen(
              initial: _index <= 2 ? ContentType.values[_index] : ContentType.live,
            ),
          )),
        ),
      ],
    );

    if (wide) {
      return Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: _go,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in _dests)
                  NavigationRailDestination(
                    icon: Icon(d.$1),
                    selectedIcon: Icon(d.$2),
                    label: Text(d.$3),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: [
          for (final d in _dests)
            NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
        ],
      ),
    );
  }
}
