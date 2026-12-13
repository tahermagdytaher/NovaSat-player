enum ContentType { live, movie, series }

extension ContentTypeLabel on ContentType {
  String get label {
    switch (this) {
      case ContentType.live:
        return 'القنوات';
      case ContentType.movie:
        return 'الأفلام';
      case ContentType.series:
        return 'المسلسلات';
    }
  }
}

enum PlaylistType { xtream, m3u }

String? str(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return (s.isEmpty || s == 'null') ? null : s;
}

int? toInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is double) return v.toInt();
  final s = v.toString().trim();
  return int.tryParse(s) ?? double.tryParse(s)?.toInt();
}

class SourceException implements Exception {
  SourceException(this.message);
  final String message;
  @override
  String toString() => message;
}

String errText(Object? e) =>
    e is SourceException ? e.message : 'حدث خطأ غير متوقع، حاول مرة أخرى';

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.type,
    this.server = '',
    this.username = '',
    this.password = '',
    this.m3uUrl = '',
    this.phone = '',
    this.code = '',
  });

  final String id;
  final String name;
  final PlaylistType type;
  final String server;
  final String username;
  final String password;
  final String m3uUrl;

  /// رقم الموبايل وكود التفعيل (للاشتراكات المفعّلة من نوفا سات)
  final String phone;
  final String code;

  bool get managed => code.isNotEmpty;

  Playlist copyWith({String? name, String? server, String? username, String? password}) => Playlist(
        id: id,
        name: name ?? this.name,
        type: type,
        server: server ?? this.server,
        username: username ?? this.username,
        password: password ?? this.password,
        m3uUrl: m3uUrl,
        phone: phone,
        code: code,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'server': server,
        'username': username,
        'password': password,
        'm3uUrl': m3uUrl,
        'phone': phone,
        'code': code,
      };

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        type: PlaylistType.values.byName(j['type'] as String),
        server: (j['server'] ?? '') as String,
        username: (j['username'] ?? '') as String,
        password: (j['password'] ?? '') as String,
        m3uUrl: (j['m3uUrl'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        code: (j['code'] ?? '') as String,
      );
}

class MediaCategory {
  const MediaCategory(this.id, this.name);
  final String id;
  final String name;
}

/// عدد العناصر وصور مرشحة كأيقونة للقسم
class CategoryMeta {
  int count = 0;
  final List<String> icons = [];
}

class MediaItem {
  const MediaItem({
    required this.id,
    required this.name,
    required this.type,
    this.icon,
    this.categoryId,
    this.url,
    this.ext,
    this.rating,
    this.epgId,
  });

  final String id;
  final String name;
  final ContentType type;
  final String? icon;
  final String? categoryId;

  /// رابط مباشر (لقوائم M3U فقط)
  final String? url;
  final String? ext;
  final String? rating;
  final String? epgId;

  String get key => '${type.name}:$id';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'icon': icon,
        'categoryId': categoryId,
        'url': url,
        'ext': ext,
        'rating': rating,
        'epgId': epgId,
      };

  factory MediaItem.fromJson(Map<String, dynamic> j) => MediaItem(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        type: ContentType.values.byName(j['type'] as String),
        icon: j['icon'] as String?,
        categoryId: j['categoryId'] as String?,
        url: j['url'] as String?,
        ext: j['ext'] as String?,
        rating: j['rating'] as String?,
        epgId: j['epgId'] as String?,
      );
}

class Episode {
  const Episode({
    required this.id,
    required this.title,
    required this.season,
    required this.number,
    this.ext,
    this.image,
    this.plot,
    this.duration,
    this.url,
  });

  final String id;
  final String title;
  final int season;
  final int number;
  final String? ext;
  final String? image;
  final String? plot;
  final String? duration;
  final String? url;

  String get key => 'ep:$id';

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'season': season,
        'number': number,
        'ext': ext,
        'image': image,
        'plot': plot,
        'duration': duration,
        'url': url,
      };

  factory Episode.fromJson(Map<String, dynamic> j) => Episode(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        season: toInt(j['season']) ?? 1,
        number: toInt(j['number']) ?? 0,
        ext: j['ext'] as String?,
        image: j['image'] as String?,
        plot: j['plot'] as String?,
        duration: j['duration'] as String?,
        url: j['url'] as String?,
      );
}

class SeriesInfo {
  const SeriesInfo({
    this.plot,
    this.cover,
    this.genre,
    this.cast,
    this.rating,
    this.releaseDate,
    this.seasons = const {},
  });

  final String? plot;
  final String? cover;
  final String? genre;
  final String? cast;
  final String? rating;
  final String? releaseDate;
  final Map<int, List<Episode>> seasons;
}

class MovieInfo {
  const MovieInfo({
    this.plot,
    this.genre,
    this.cast,
    this.director,
    this.rating,
    this.duration,
    this.releaseDate,
    this.cover,
    this.backdrop,
  });

  final String? plot;
  final String? genre;
  final String? cast;
  final String? director;
  final String? rating;
  final String? duration;
  final String? releaseDate;
  final String? cover;
  final String? backdrop;
}

class EpgEntry {
  const EpgEntry({
    required this.title,
    required this.description,
    required this.start,
    required this.end,
  });

  final String title;
  final String description;
  final DateTime start;
  final DateTime end;
}

class AccountInfo {
  const AccountInfo({
    required this.status,
    this.expDate,
    this.maxConnections,
    this.activeConnections,
    this.isTrial = false,
  });

  final String status;
  final DateTime? expDate;
  final String? maxConnections;
  final String? activeConnections;
  final bool isTrial;
}

class HistoryEntry {
  const HistoryEntry({
    required this.key,
    required this.item,
    this.episode,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAt,
  });

  final String key;
  final MediaItem item;
  final Episode? episode;
  final int positionMs;
  final int durationMs;
  final DateTime updatedAt;

  double get progress => durationMs <= 0 ? 0 : positionMs / durationMs;

  String get title {
    final e = episode;
    return e == null ? item.name : '${item.name} • م${e.season} ح${e.number}';
  }

  String? get image => episode?.image ?? item.icon;

  Map<String, dynamic> toJson() => {
        'key': key,
        'item': item.toJson(),
        'episode': episode?.toJson(),
        'pos': positionMs,
        'dur': durationMs,
        'at': updatedAt.millisecondsSinceEpoch,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        key: j['key'] as String,
        item: MediaItem.fromJson(Map<String, dynamic>.from(j['item'] as Map)),
        episode: j['episode'] == null
            ? null
            : Episode.fromJson(Map<String, dynamic>.from(j['episode'] as Map)),
        positionMs: toInt(j['pos']) ?? 0,
        durationMs: toInt(j['dur']) ?? 0,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(toInt(j['at']) ?? 0),
      );
}
