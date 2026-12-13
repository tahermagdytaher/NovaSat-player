import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/content_source.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';

/// شاشة تصفح الأقسام لنوع واحد (قنوات / أفلام / مسلسلات)
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key, required this.type});
  final ContentType type;

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  static const _all = MediaCategory('', 'الكل');

  List<MediaCategory>? _cats;
  Object? _catErr;
  MediaCategory _selected = _all;
  List<MediaItem>? _items;
  Object? _itemsErr;
  String _filter = '';
  int _req = 0;
  Map<String, CategoryMeta> _meta = const {};
  int? _total;
  final _filterCtl = TextEditingController();

  bool get _isLive => widget.type == ContentType.live;

  IconData get _typeIcon {
    switch (widget.type) {
      case ContentType.live:
        return Icons.live_tv_rounded;
      case ContentType.movie:
        return Icons.movie_rounded;
      case ContentType.series:
        return Icons.video_library_rounded;
    }
  }

  String _countLabel(int n) {
    switch (widget.type) {
      case ContentType.live:
        return '$n قناة';
      case ContentType.movie:
        return '$n فيلم';
      case ContentType.series:
        return '$n مسلسل';
    }
  }

  int? _count(MediaCategory c) => c.id.isEmpty ? _total : _meta[c.id]?.count;

  String? _subtitle(MediaCategory c) {
    final n = _count(c);
    return n == null ? null : _countLabel(n);
  }

  Widget _logo(MediaCategory c, double size) => c.id.isEmpty
      ? CategoryLogo(icons: const [], size: size, fallback: Icons.apps_rounded)
      : CategoryLogo(
          icons: _meta[c.id]?.icons ?? const [],
          size: size,
          fallback: _typeIcon,
          cover: !_isLive,
        );

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadCats);
  }

  @override
  void dispose() {
    _filterCtl.dispose();
    super.dispose();
  }

  Future<void> _loadCats() async {
    final src = context.read<AppState>().source;
    if (src == null) return;
    setState(() {
      _cats = null;
      _catErr = null;
    });
    try {
      final c = await src.categories(widget.type);
      if (!mounted) return;
      setState(() => _cats = c);
      _select(c.isNotEmpty ? c.first : _all);
      _loadMeta(src);
    } catch (e) {
      if (mounted) setState(() => _catErr = e);
    }
  }

  /// يحمّل كل المحتوى مرة واحدة في الخلفية علشان يطلع لوجو وعدد لكل قسم
  Future<void> _loadMeta(ContentSource src) async {
    try {
      final all = await src.items(widget.type);
      final meta = <String, CategoryMeta>{};
      for (final it in all) {
        final id = it.categoryId;
        if (id == null) continue;
        final m = meta.putIfAbsent(id, () => CategoryMeta());
        m.count++;
        final ic = it.icon;
        if (m.icons.length < 3 && ic != null && ic.startsWith('http') && !m.icons.contains(ic)) {
          m.icons.add(ic);
        }
      }
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _total = all.length;
      });
    } catch (_) {
      // الأيقونات تحسين شكلي فقط — نتجاهل الخطأ
    }
  }

  Future<void> _select(MediaCategory c) async {
    final src = context.read<AppState>().source;
    if (src == null) return;
    final req = ++_req;
    setState(() {
      _selected = c;
      _items = null;
      _itemsErr = null;
      _filter = '';
      _filterCtl.clear();
    });
    try {
      final it = await src.items(widget.type, categoryId: c.id.isEmpty ? null : c.id);
      if (!mounted || req != _req) return;
      setState(() => _items = it);
    } catch (e) {
      if (!mounted || req != _req) return;
      setState(() => _itemsErr = e);
    }
  }

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<MediaCategory>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CategorySheet(
        title: 'أقسام ${widget.type.label}',
        cats: [_all, ...?_cats],
        selected: _selected,
        logo: _logo,
        subtitle: _subtitle,
      ),
    );
    if (picked != null) _select(picked);
  }

  @override
  Widget build(BuildContext context) {
    final err = _catErr;
    if (err != null) return ErrorView(message: errText(err), onRetry: _loadCats);
    final cats = _cats;
    if (cats == null) return const LoadingView();
    if (cats.isEmpty && (_items?.isEmpty ?? false)) {
      return EmptyView(text: 'لا يوجد ${widget.type.label} في هذا الاشتراك');
    }

    final wide = MediaQuery.sizeOf(context).width >= 800;
    if (wide) return Row(children: [_sideList([_all, ...cats]), const VerticalDivider(width: 1), Expanded(child: _gridArea())]);

    return Column(
      children: [
        _selector(),
        Expanded(child: _gridArea()),
      ],
    );
  }

  /// زرار القسم الحالي (للموبايل) — بيفتح شبكة الأقسام
  Widget _selector() {
    final sub = _subtitle(_selected);
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Material(
        color: kCardColor,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _pickCategory,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                _logo(_selected, 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_selected.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      if (sub != null)
                        Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: primary.withAlpha(40),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.grid_view_rounded, size: 18, color: primary),
                      const SizedBox(width: 6),
                      Text('الأقسام', style: TextStyle(color: primary, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// قائمة الأقسام الجانبية (تابلت / تلفزيون)
  Widget _sideList(List<MediaCategory> all) {
    final primary = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: 280,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        itemCount: all.length,
        itemBuilder: (context, i) {
          final c = all[i];
          final sel = c.id == _selected.id;
          final sub = _subtitle(c);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              selected: sel,
              selectedTileColor: primary.withAlpha(45),
              leading: _logo(c, 38),
              title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: sub == null ? null : Text(sub, style: const TextStyle(fontSize: 11.5)),
              onTap: () => _select(c),
            ),
          );
        },
      ),
    );
  }

  Widget _gridArea() {
    Widget body;
    final err = _itemsErr;
    final items = _items;
    if (err != null) {
      body = ErrorView(message: errText(err), onRetry: () => _select(_selected));
    } else if (items == null) {
      body = const LoadingView();
    } else {
      final q = _filter.trim().toLowerCase();
      final list = q.isEmpty ? items : items.where((e) => e.name.toLowerCase().contains(q)).toList();
      body = list.isEmpty ? const EmptyView(text: 'لا يوجد محتوى') : MediaGrid(items: list);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: TextField(
            controller: _filterCtl,
            onChanged: (v) => setState(() => _filter = v),
            decoration: inputDeco('بحث في "${_selected.name}"', icon: Icons.search).copyWith(
              isDense: true,
            ),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}

/// شبكة الأقسام بالأيقونات + بحث
class _CategorySheet extends StatefulWidget {
  const _CategorySheet({
    required this.title,
    required this.cats,
    required this.selected,
    required this.logo,
    required this.subtitle,
  });

  final String title;
  final List<MediaCategory> cats;
  final MediaCategory selected;
  final Widget Function(MediaCategory c, double size) logo;
  final String? Function(MediaCategory c) subtitle;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.cats
        : widget.cats.where((c) => c.name.toLowerCase().contains(q)).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: inputDeco('ابحث عن قسم', icon: Icons.search).copyWith(isDense: true),
            ),
          ),
          Expanded(
            child: GridView.builder(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 130,
                childAspectRatio: 0.82,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final c = list[i];
                final sel = c.id == widget.selected.id;
                final sub = widget.subtitle(c);
                return Material(
                  color: sel ? primary.withAlpha(50) : kCardColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: sel ? primary : Colors.transparent, width: 2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    autofocus: sel,
                    onTap: () => Navigator.pop(context, c),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        children: [
                          Expanded(
                            child: Center(child: widget.logo(c, 58)),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            c.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12.5, height: 1.2),
                          ),
                          if (sub != null)
                            Text(sub, style: const TextStyle(fontSize: 11, color: Colors.white54)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
