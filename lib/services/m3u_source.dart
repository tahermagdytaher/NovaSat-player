import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models.dart';
import 'content_source.dart';

class M3uData {
  M3uData(this.cats, this.items);
  final Map<ContentType, List<MediaCategory>> cats;
  final Map<ContentType, List<MediaItem>> items;
}

class M3uSource implements ContentSource {
  M3uSource(this.playlist);

  final Playlist playlist;
  Future<M3uData>? _loading;

  Future<M3uData> _data() {
    final existing = _loading;
    if (existing != null) return existing;
    final f = _load();
    _loading = f;
    f.then((_) {}, onError: (_) => _loading = null);
    return f;
  }

  Future<M3uData> _load() async {
    var url = playlist.m3uUrl.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) url = 'http://$url';
    final uri = Uri.tryParse(url);
    if (uri == null) throw SourceException('رابط القائمة غير صحيح');
    http.Response res;
    try {
      res = await http
          .get(uri, headers: const {'User-Agent': kUserAgent})
          .timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw SourceException('انتهت مهلة تحميل القائمة، حاول مرة أخرى');
    } catch (_) {
      throw SourceException('تعذر تحميل القائمة، تأكد من الرابط والإنترنت');
    }
    if (res.statusCode != 200) {
      throw SourceException('الخادم رد بخطأ (${res.statusCode})');
    }
    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (!body.contains('#EXTINF')) {
      throw SourceException('الرابط لا يحتوي على قائمة M3U صالحة');
    }
    return compute(parseM3u, body);
  }

  @override
  Future<List<MediaCategory>> categories(ContentType type) async =>
      (await _data()).cats[type] ?? const [];

  @override
  Future<List<MediaItem>> items(ContentType type, {String? categoryId}) async {
    final all = (await _data()).items[type] ?? const <MediaItem>[];
    if (categoryId == null) return all;
    return all.where((e) => e.categoryId == categoryId).toList();
  }

  @override
  Future<SeriesInfo> seriesInfo(MediaItem item) async => const SeriesInfo();

  @override
  Future<MovieInfo?> movieInfo(MediaItem item) async => null;

  @override
  Future<List<EpgEntry>> shortEpg(MediaItem item) async => const [];

  @override
  Future<AccountInfo?> accountInfo() async => null;

  @override
  List<String> itemUrls(MediaItem item) {
    final u = item.url;
    return u == null ? const [] : [u];
  }

  @override
  List<String> episodeUrls(Episode episode) {
    final u = episode.url;
    return u == null ? const [] : [u];
  }

  @override
  void clearCache() => _loading = null;
}

// ---------------------------------------------------------------------------
// تحليل ملف M3U (يعمل في Isolate منفصل حتى لا يعلق التطبيق مع القوائم الكبيرة)

final _attrRe = RegExp(r'([\w-]+)="([^"]*)"');
final _videoExtRe = RegExp(r'\.(mp4|mkv|avi|mov|wmv)(\?|$)');

M3uData parseM3u(String body) {
  final cats = {for (final t in ContentType.values) t: <MediaCategory>[]};
  final seen = {for (final t in ContentType.values) t: <String>{}};
  final items = {for (final t in ContentType.values) t: <MediaItem>[]};

  String? info;
  String? grp;
  for (final raw in const LineSplitter().convert(body)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF')) {
      info = line;
      continue;
    }
    if (line.startsWith('#EXTGRP:')) {
      grp = line.substring(8).trim();
      continue;
    }
    if (line.startsWith('#')) continue;

    final url = line;
    final attrs = <String, String>{};
    var name = url;
    final inf = info;
    if (inf != null) {
      for (final m in _attrRe.allMatches(inf)) {
        attrs[m.group(1)!.toLowerCase()] = m.group(2)!;
      }
      final idx = _nameComma(inf);
      if (idx >= 0 && idx < inf.length - 1) name = inf.substring(idx + 1).trim();
      if (name.isEmpty || name == url) name = attrs['tvg-name'] ?? url;
    }
    final gt = attrs['group-title']?.trim() ?? '';
    final group = gt.isNotEmpty ? gt : (grp ?? 'عام');
    final type = _classify(url, group);
    if (seen[type]!.add(group)) cats[type]!.add(MediaCategory(group, group));
    final logo = attrs['tvg-logo']?.trim() ?? '';
    final tvgId = attrs['tvg-id']?.trim() ?? '';
    items[type]!.add(MediaItem(
      id: url,
      name: name,
      type: type,
      icon: logo.isEmpty ? null : logo,
      categoryId: group,
      url: url,
      epgId: tvgId.isEmpty ? null : tvgId,
    ));
    info = null;
    grp = null;
  }
  return M3uData(cats, items);
}

int _nameComma(String s) {
  var inQuotes = false;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == '"') {
      inQuotes = !inQuotes;
    } else if (c == ',' && !inQuotes) {
      return i;
    }
  }
  return -1;
}

ContentType _classify(String url, String group) {
  final u = url.toLowerCase();
  final g = group.toLowerCase();
  if (u.contains('/series/')) return ContentType.series;
  if (u.contains('/movie/')) return ContentType.movie;
  const seriesKw = ['series', 'مسلسل', 'مسلسلات', 'tv show', 'shows'];
  const movieKw = ['movie', 'vod', 'film', 'افلام', 'أفلام', 'فيلم', 'سينما', 'cinema'];
  if (seriesKw.any((k) => g.contains(k))) return ContentType.series;
  if (movieKw.any((k) => g.contains(k))) return ContentType.movie;
  if (_videoExtRe.hasMatch(u)) return ContentType.movie;
  return ContentType.live;
}
