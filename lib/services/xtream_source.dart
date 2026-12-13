import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models.dart';
import 'content_source.dart';

class XtreamSource implements ContentSource {
  XtreamSource(this.playlist, {this.liveFormat = 'ts'});

  final Playlist playlist;
  final String liveFormat;
  final http.Client _client = http.Client();
  final Map<String, dynamic> _cache = {};

  static const _catAction = {
    ContentType.live: 'get_live_categories',
    ContentType.movie: 'get_vod_categories',
    ContentType.series: 'get_series_categories',
  };
  static const _itemsAction = {
    ContentType.live: 'get_live_streams',
    ContentType.movie: 'get_vod_streams',
    ContentType.series: 'get_series',
  };

  String get base {
    var s = playlist.server.trim();
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    for (final suffix in const ['/player_api.php', '/get.php']) {
      if (s.endsWith(suffix)) s = s.substring(0, s.length - suffix.length);
    }
    return s;
  }

  String get _u => Uri.encodeComponent(playlist.username.trim());
  String get _p => Uri.encodeComponent(playlist.password.trim());

  Future<dynamic> _api(Map<String, String> params, {bool cache = true}) async {
    final key = params.entries.map((e) => '${e.key}=${e.value}').join('&');
    if (cache && _cache.containsKey(key)) return _cache[key];
    final data = await _fetch(params);
    if (cache) _cache[key] = data;
    return data;
  }

  Future<dynamic> _fetch(Map<String, String> params) async {
    final uri = Uri.parse('$base/player_api.php').replace(queryParameters: {
      'username': playlist.username.trim(),
      'password': playlist.password.trim(),
      ...params,
    });
    http.Response res;
    try {
      res = await _client
          .get(uri, headers: const {'User-Agent': kUserAgent})
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw SourceException('انتهت مهلة الاتصال بالخادم، حاول مرة أخرى');
    } catch (_) {
      throw SourceException('تعذر الاتصال بالخادم، تأكد من الرابط والإنترنت');
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw SourceException('اسم المستخدم أو كلمة المرور غير صحيحة');
    }
    if (res.statusCode != 200) {
      throw SourceException('الخادم رد بخطأ (${res.statusCode})');
    }
    final body = utf8.decode(res.bodyBytes, allowMalformed: true).trim();
    if (body.isEmpty) return null;
    try {
      return body.length > 150000 ? await compute(_decode, body) : jsonDecode(body);
    } catch (_) {
      throw SourceException('رد غير متوقع من الخادم، تأكد من رابط السيرفر');
    }
  }

  String? _rating(dynamic v) {
    final s = str(v);
    if (s == null) return null;
    final d = double.tryParse(s);
    if (d == null || d <= 0) return null;
    return d.toStringAsFixed(1);
  }

  @override
  Future<AccountInfo?> accountInfo() async {
    final data = await _api(const {}, cache: false);
    if (data is! Map || data['user_info'] is! Map) {
      throw SourceException('بيانات الدخول غير صحيحة أو السيرفر غير مدعوم');
    }
    final u = data['user_info'] as Map;
    if (str(u['auth']) == '0') {
      throw SourceException('اسم المستخدم أو كلمة المرور غير صحيحة');
    }
    final exp = toInt(u['exp_date']);
    return AccountInfo(
      status: str(u['status']) ?? '-',
      expDate: exp == null ? null : DateTime.fromMillisecondsSinceEpoch(exp * 1000),
      maxConnections: str(u['max_connections']),
      activeConnections: str(u['active_cons']),
      isTrial: str(u['is_trial']) == '1',
    );
  }

  @override
  Future<List<MediaCategory>> categories(ContentType type) async {
    final data = await _api({'action': _catAction[type]!});
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((m) => MediaCategory(
              str(m['category_id']) ?? '',
              str(m['category_name']) ?? 'بدون اسم',
            ))
        .where((c) => c.id.isNotEmpty)
        .toList();
  }

  @override
  Future<List<MediaItem>> items(ContentType type, {String? categoryId}) async {
    final params = {'action': _itemsAction[type]!};
    if (categoryId != null) params['category_id'] = categoryId;
    final data = await _api(params);
    if (data is! List) return [];
    final out = <MediaItem>[];
    final isSeries = type == ContentType.series;
    for (final m in data.whereType<Map>()) {
      final id = str(isSeries ? m['series_id'] : m['stream_id']);
      if (id == null) continue;
      out.add(MediaItem(
        id: id,
        name: str(m['name']) ?? 'بدون اسم',
        type: type,
        icon: str(isSeries ? m['cover'] : m['stream_icon']),
        categoryId: str(m['category_id']),
        ext: str(m['container_extension']),
        rating: _rating(m['rating']),
        epgId: str(m['epg_channel_id']),
      ));
    }
    return out;
  }

  @override
  Future<SeriesInfo> seriesInfo(MediaItem item) async {
    final data = await _api({'action': 'get_series_info', 'series_id': item.id});
    final Map info = (data is Map && data['info'] is Map)
        ? data['info'] as Map
        : const <dynamic, dynamic>{};
    final seasons = <int, List<Episode>>{};
    final eps = data is Map ? data['episodes'] : null;
    Iterable<dynamic> groups = const [];
    if (eps is Map) {
      groups = eps.values;
    } else if (eps is List) {
      groups = eps;
    }
    for (final g in groups) {
      final list = g is List ? g : [g];
      for (final e in list.whereType<Map>()) {
        final id = str(e['id']);
        if (id == null) continue;
        final Map ei = e['info'] is Map ? e['info'] as Map : const <dynamic, dynamic>{};
        final season = toInt(e['season']) ?? 1;
        final number = toInt(e['episode_num']) ?? 0;
        seasons.putIfAbsent(season, () => []).add(Episode(
              id: id,
              title: str(e['title']) ?? 'الحلقة $number',
              season: season,
              number: number,
              ext: str(e['container_extension']),
              image: str(ei['movie_image']) ?? str(info['cover']) ?? item.icon,
              plot: str(ei['plot']),
              duration: str(ei['duration']),
            ));
      }
    }
    for (final l in seasons.values) {
      l.sort((a, b) => a.number.compareTo(b.number));
    }
    final sortedKeys = seasons.keys.toList()..sort();
    return SeriesInfo(
      plot: str(info['plot']),
      cover: str(info['cover']) ?? item.icon,
      genre: str(info['genre']),
      cast: str(info['cast']),
      rating: _rating(info['rating']),
      releaseDate: str(info['releaseDate']) ?? str(info['release_date']),
      seasons: {for (final k in sortedKeys) k: seasons[k]!},
    );
  }

  @override
  Future<MovieInfo?> movieInfo(MediaItem item) async {
    final data = await _api({'action': 'get_vod_info', 'vod_id': item.id});
    if (data is! Map || data['info'] is! Map) return null;
    final i = data['info'] as Map;
    final b = i['backdrop_path'];
    final backdrop = (b is List && b.isNotEmpty) ? str(b.first) : str(b is List ? null : b);
    return MovieInfo(
      plot: str(i['plot']) ?? str(i['description']),
      genre: str(i['genre']),
      cast: str(i['cast']) ?? str(i['actors']),
      director: str(i['director']),
      rating: _rating(i['rating']),
      duration: str(i['duration']),
      releaseDate: str(i['releasedate']) ?? str(i['release_date']),
      cover: str(i['movie_image']) ?? str(i['cover_big']) ?? item.icon,
      backdrop: backdrop,
    );
  }

  String _b64(dynamic v) {
    final s = str(v);
    if (s == null) return '';
    try {
      return utf8.decode(base64.decode(s), allowMalformed: true);
    } catch (_) {
      return s;
    }
  }

  @override
  Future<List<EpgEntry>> shortEpg(MediaItem item) async {
    try {
      final data = await _api(
        {'action': 'get_short_epg', 'stream_id': item.id, 'limit': '4'},
        cache: false,
      );
      final list = data is Map ? data['epg_listings'] : null;
      if (list is! List) return [];
      final out = <EpgEntry>[];
      for (final e in list.whereType<Map>()) {
        final s = toInt(e['start_timestamp']);
        final en = toInt(e['stop_timestamp']);
        final start = s != null
            ? DateTime.fromMillisecondsSinceEpoch(s * 1000)
            : DateTime.tryParse(str(e['start']) ?? '');
        final end = en != null
            ? DateTime.fromMillisecondsSinceEpoch(en * 1000)
            : DateTime.tryParse(str(e['end']) ?? '');
        if (start == null || end == null) continue;
        out.add(EpgEntry(
          title: _b64(e['title']),
          description: _b64(e['description']),
          start: start,
          end: end,
        ));
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  @override
  List<String> itemUrls(MediaItem item) {
    switch (item.type) {
      case ContentType.live:
        final alt = liveFormat == 'm3u8' ? 'ts' : 'm3u8';
        return [
          '$base/live/$_u/$_p/${item.id}.$liveFormat',
          '$base/live/$_u/$_p/${item.id}.$alt',
          '$base/$_u/$_p/${item.id}',
        ];
      case ContentType.movie:
        return ['$base/movie/$_u/$_p/${item.id}.${item.ext ?? 'mp4'}'];
      case ContentType.series:
        return const [];
    }
  }

  @override
  List<String> episodeUrls(Episode episode) =>
      ['$base/series/$_u/$_p/${episode.id}.${episode.ext ?? 'mp4'}'];

  @override
  void clearCache() => _cache.clear();
}

dynamic _decode(String body) => jsonDecode(body);
