import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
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
  final _filterCtl = TextEditingController();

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
    } catch (e) {
      if (mounted) setState(() => _catErr = e);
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
    final cats = [_all, ...?_cats];
    final picked = await showModalBottomSheet<MediaCategory>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CategorySheet(cats: cats, selected: _selected),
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
    if (wide) {
      final all = [_all, ...cats];
      return Row(
        children: [
          SizedBox(
            width: 250,
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: all.length,
              itemBuilder: (context, i) {
                final c = all[i];
                return ListTile(
                  dense: true,
                  selected: c.id == _selected.id,
                  selectedTileColor: Theme.of(context).colorScheme.primary.withAlpha(40),
                  title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => _select(c),
                );
              },
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _gridArea()),
        ],
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _pickCategory,
              icon: const Icon(Icons.category_outlined),
              label: Row(
                children: [
                  Expanded(
                    child: Text(_selected.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  const Icon(Icons.expand_more),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: _gridArea()),
      ],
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

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({required this.cats, required this.selected});
  final List<MediaCategory> cats;
  final MediaCategory selected;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.cats
        : widget.cats.where((c) => c.name.toLowerCase().contains(q)).toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: inputDeco('ابحث عن قسم', icon: Icons.search).copyWith(isDense: true),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: scroll,
              itemCount: list.length,
              itemBuilder: (context, i) {
                final c = list[i];
                final sel = c.id == widget.selected.id;
                return ListTile(
                  selected: sel,
                  leading: Icon(sel ? Icons.check_circle : Icons.folder_outlined),
                  title: Text(c.name),
                  onTap: () => Navigator.pop(context, c),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
