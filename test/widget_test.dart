import 'package:flutter_test/flutter_test.dart';
import 'package:novasat_tv/models.dart';
import 'package:novasat_tv/services/m3u_source.dart';

void main() {
  test('M3U parser classifies live, movies and series', () {
    const body = '#EXTM3U\n'
        '#EXTINF:-1 tvg-id="bein1" tvg-logo="http://x/l.png" group-title="Sports",beIN 1\n'
        'http://host/live/u/p/1.ts\n'
        '#EXTINF:-1 group-title="أفلام عربي",فيلم تجريبي\n'
        'http://host/movie/u/p/2.mp4\n'
        '#EXTINF:-1 group-title="مسلسلات",مسلسل ح1\n'
        'http://host/series/u/p/3.mkv\n';
    final d = parseM3u(body);
    expect(d.items[ContentType.live]!.single.name, 'beIN 1');
    expect(d.items[ContentType.movie]!.single.categoryId, 'أفلام عربي');
    expect(d.items[ContentType.series]!.length, 1);
  });
}
