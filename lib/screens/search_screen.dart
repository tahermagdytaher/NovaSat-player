import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initial = ContentType.live});
  final ContentType initial;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late ContentType _type;
  String _q = '';
  List<MediaItem>? _all;
  Object? _err;
  Timer? _debounce;
  int _req = 0;

  @override
  void initState() {
    super.initState();
    _type = widget.initial;
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final src = context.read<AppState>().source;
    if (src == null) return;
    final req = ++_req;
    setState(() {
      _all = null;
      _err = null;
    });
    try {
      final l = await src.items(_type);
      if (mounted && req == _req) setState(() => _all = l);
    } catch (e) {
      if (mounted && req == _req) setState(() => _err = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    final err = _err;
    final all = _all;
    final q = _q.trim().toLowerCase();
    if (err != null) {
      body = ErrorView(message: errText(err), onRetry: _load);
    } else if (all == null) {
      body = const LoadingView();
    } else if (q.length < 2) {
      body = const EmptyView(icon: Icons.search, text: 'اكتب حرفين على الأقل للبحث');
    } else {
      final res = all.where((e) => e.name.toLowerCase().contains(q)).take(300).toList();
      body = res.isEmpty ? const EmptyView(text: 'لا توجد نتائج') : MediaGrid(items: res);
    }

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: const InputDecoration(hintText: 'ابحث باسم القناة أو الفيلم أو المسلسل...', border: InputBorder.none),
          onChanged: (v) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 300), () {
              if (mounted) setState(() => _q = v);
            });
          },
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<ContentType>(
              segments: [
                for (final t in ContentType.values) ButtonSegment(value: t, label: Text(t.label)),
              ],
              selected: {_type},
              onSelectionChanged: (v) {
                _type = v.first;
                _load();
              },
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
