import '../models.dart';
import 'm3u_source.dart';
import 'xtream_source.dart';

/// واجهة موحدة لمصادر المحتوى (Xtream Codes أو قائمة M3U)
abstract class ContentSource {
  static ContentSource create(Playlist p, {String liveFormat = 'ts'}) =>
      p.type == PlaylistType.xtream
          ? XtreamSource(p, liveFormat: liveFormat)
          : M3uSource(p);

  Future<List<MediaCategory>> categories(ContentType type);

  /// [categoryId] = null يعني كل المحتوى من هذا النوع
  Future<List<MediaItem>> items(ContentType type, {String? categoryId});

  Future<SeriesInfo> seriesInfo(MediaItem item);

  Future<MovieInfo?> movieInfo(MediaItem item);

  Future<List<EpgEntry>> shortEpg(MediaItem item);

  Future<AccountInfo?> accountInfo();

  /// روابط التشغيل بالترتيب (يجرب التالي لو الأول فشل)
  List<String> itemUrls(MediaItem item);

  List<String> episodeUrls(Episode episode);

  void clearCache();
}
