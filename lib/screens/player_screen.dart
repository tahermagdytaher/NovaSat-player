import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../models.dart';
import '../services/content_source.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// المشغل: يدعم البث المباشر (مع التنقل بين القنوات) والأفلام والحلقات (مع الاستئناف والحلقة التالية)
class PlayerScreen extends StatefulWidget {
  const PlayerScreen._({
    required this.item,
    this.channels,
    this.episodes,
    this.index = 0,
    this.fromStart = false,
  });

  factory PlayerScreen.live({required List<MediaItem> channels, required int index}) =>
      PlayerScreen._(item: channels[index], channels: channels, index: index);

  factory PlayerScreen.movie(MediaItem item, {bool fromStart = false}) =>
      PlayerScreen._(item: item, fromStart: fromStart);

  factory PlayerScreen.episode({
    required MediaItem series,
    required List<Episode> episodes,
    required int index,
    bool fromStart = false,
  }) =>
      PlayerScreen._(item: series, episodes: episodes, index: index, fromStart: fromStart);

  final MediaItem item;
  final List<MediaItem>? channels;
  final List<Episode>? episodes;
  final int index;
  final bool fromStart;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final AppState _state;
  VideoPlayerController? _c;
  late int _index;
  int _gen = 0;

  bool _loading = true;
  String? _error;
  bool _controls = true;
  bool _seeking = false;
  double _seekValue = 0;
  bool _handlingError = false;
  bool _ended = false;
  int _retries = 0;
  int _fitMode = 0;
  String? _banner;
  List<EpgEntry> _epg = const [];
  Offset? _doubleTapPos;

  Timer? _hideTimer;
  Timer? _saveTimer;
  Timer? _bannerTimer;

  final _rootFocus = FocusNode(debugLabel: 'player');
  final _playFocus = FocusNode(debugLabel: 'play');

  static const _fitLabels = ['الحجم الأصلي', 'ملء الشاشة', 'تمديد'];
  static const _fitIcons = [Icons.fit_screen, Icons.crop_free, Icons.aspect_ratio];

  bool get _isLive => widget.channels != null;
  MediaItem get _channel => widget.channels![_index];

  Episode? get _episode {
    final e = widget.episodes;
    return e == null ? null : e[_index];
  }

  bool get _hasNextEpisode {
    final e = widget.episodes;
    return e != null && _index < e.length - 1;
  }

  String get _historyKey => _episode?.key ?? widget.item.key;

  String get _title {
    if (_isLive) return '${_index + 1}. ${_channel.name}';
    final ep = _episode;
    if (ep != null) return '${widget.item.name} • الموسم ${ep.season} • الحلقة ${ep.number}';
    return widget.item.name;
  }

  @override
  void initState() {
    super.initState();
    _state = context.read<AppState>();
    _index = widget.index;
    WakelockPlus.enable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) => _saveProgress());
    _open(resume: !widget.fromStart);
  }

  @override
  void dispose() {
    _saveProgress();
    Future<void>.delayed(Duration.zero, _state.touch);
    _gen++;
    _hideTimer?.cancel();
    _saveTimer?.cancel();
    _bannerTimer?.cancel();
    final c = _c;
    _c = null;
    c?.removeListener(_onTick);
    c?.dispose();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    _rootFocus.dispose();
    _playFocus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ playback

  Future<void> _open({bool resume = true}) async {
    final gen = ++_gen;
    final old = _c;
    _c = null;
    setState(() {
      _loading = true;
      _error = null;
      _epg = const [];
      _ended = false;
    });
    old?.removeListener(_onTick);
    await old?.dispose();
    _handlingError = false;
    if (!mounted || gen != _gen) return;

    final ContentSource? src = _state.source;
    if (src == null) return;
    final ep = _episode;
    final List<String> urls;
    if (_isLive) {
      urls = src.itemUrls(_channel);
      _loadEpg(src, gen);
    } else if (ep != null) {
      urls = src.episodeUrls(ep);
    } else {
      urls = src.itemUrls(widget.item);
    }

    for (final u in urls) {
      final uri = Uri.tryParse(u);
      if (uri == null) continue;
      final c = VideoPlayerController.networkUrl(
        uri,
        formatHint: u.contains('.m3u8') ? VideoFormat.hls : null,
        httpHeaders: const {'User-Agent': kUserAgent},
      );
      try {
        await c.initialize().timeout(const Duration(seconds: 25));
      } catch (_) {
        await c.dispose();
        if (!mounted || gen != _gen) return;
        continue;
      }
      if (!mounted || gen != _gen) {
        await c.dispose();
        return;
      }
      _c = c;
      c.addListener(_onTick);
      if (!_isLive && resume) {
        final h = _state.progress(_historyKey);
        if (h != null && h.progress > 0.02 && h.progress < 0.95) {
          await c.seekTo(Duration(milliseconds: h.positionMs));
        }
      }
      await c.play();
      _retries = 0;
      if (mounted) setState(() => _loading = false);
      _scheduleHide();
      return;
    }

    if (mounted && gen == _gen) {
      setState(() {
        _loading = false;
        _controls = true;
        _error = 'تعذر تشغيل المحتوى.\nتأكد من صلاحية الاشتراك واتصال الإنترنت ثم حاول مرة أخرى.';
      });
    }
  }

  void _onTick() {
    final c = _c;
    if (c == null || !mounted) return;
    final v = c.value;
    if (v.hasError) {
      if (_handlingError) return;
      _handlingError = true;
      if (_isLive && _retries < 3) {
        _retries++;
        _flash('جاري إعادة الاتصال...');
        Future<void>.delayed(const Duration(seconds: 2), () {
          if (mounted) _open();
        });
      } else {
        setState(() {
          _error = 'انقطع التشغيل. اضغط إعادة المحاولة.';
          _controls = true;
        });
      }
      return;
    }
    if (!_isLive &&
        !_ended &&
        v.isInitialized &&
        v.duration > Duration.zero &&
        !v.isPlaying &&
        v.position >= v.duration - const Duration(milliseconds: 800)) {
      _ended = true;
      _onEnded();
      return;
    }
    if (!_seeking) setState(() {});
  }

  void _onEnded() {
    _saveProgress();
    if (_hasNextEpisode) {
      _index++;
      _flash('الحلقة التالية');
      _open(resume: false);
    } else {
      setState(() => _controls = true);
    }
  }

  void _loadEpg(ContentSource src, int gen) {
    src.shortEpg(_channel).then((l) {
      if (mounted && gen == _gen) setState(() => _epg = l);
    });
  }

  void _saveProgress() {
    if (_isLive) return;
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    final d = c.value.duration;
    if (d.inSeconds < 60) return;
    _state.saveProgress(HistoryEntry(
      key: _historyKey,
      item: widget.item,
      episode: _episode,
      positionMs: c.value.position.inMilliseconds,
      durationMs: d.inMilliseconds,
      updatedAt: DateTime.now(),
    ));
  }

  // ------------------------------------------------------------ actions

  void _flash(String text) {
    _bannerTimer?.cancel();
    setState(() => _banner = text);
    _bannerTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _banner = null);
    });
  }

  void _showControls() {
    setState(() => _controls = true);
    _scheduleHide();
  }

  void _hideControls() {
    setState(() => _controls = false);
    _rootFocus.requestFocus();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _error == null && !_seeking && (_c?.value.isPlaying ?? false)) {
        _hideControls();
      }
    });
  }

  void _toggleControls() => _controls ? _hideControls() : _showControls();

  void _togglePlay() {
    final c = _c;
    if (c == null) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      c.play();
    }
    _showControls();
  }

  void _seekBy(int seconds) {
    final c = _c;
    if (c == null || _isLive || !c.value.isInitialized) return;
    var p = c.value.position + Duration(seconds: seconds);
    if (p < Duration.zero) p = Duration.zero;
    if (p > c.value.duration) p = c.value.duration;
    c.seekTo(p);
    _flash(seconds > 0 ? '+$seconds ثانية' : '$seconds ثانية');
  }

  void _zap(int delta) {
    if (!_isLive) return;
    final n = widget.channels!.length;
    if (n <= 1) return;
    _index = (_index + delta) % n;
    _retries = 0;
    _flash(_title);
    _open();
  }

  void _nextEpisode() {
    if (!_hasNextEpisode) return;
    _saveProgress();
    _index++;
    _open(resume: false);
  }

  void _cycleFit() {
    setState(() => _fitMode = (_fitMode + 1) % 3);
    _flash(_fitLabels[_fitMode]);
    _scheduleHide();
  }

  void _retry() {
    _retries = 0;
    _open();
  }

  // ------------------------------------------------------------ remote control

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;

    if (k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause) {
      _togglePlay();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.channelUp) {
      _zap(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.channelDown) {
      _zap(-1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaFastForward) {
      _seekBy(30);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaRewind) {
      _seekBy(-30);
      return KeyEventResult.handled;
    }

    // لو أزرار التحكم ظاهرة نسيب الأسهم تتنقل بين الأزرار
    if (_controls || _error != null) return KeyEventResult.ignored;

    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.space) {
      _showControls();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _playFocus.requestFocus();
      });
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _isLive ? _zap(1) : _showControls();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      _isLive ? _zap(-1) : _showControls();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      _isLive ? _showControls() : _seekBy(10);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      _isLive ? _showControls() : _seekBy(-10);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final ready = c != null && c.value.isInitialized;
    final buffering = _loading || (ready && c!.value.isBuffering);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _rootFocus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleControls,
          onDoubleTapDown: (d) => _doubleTapPos = d.localPosition,
          onDoubleTap: () {
            final pos = _doubleTapPos;
            if (pos == null || _isLive) return;
            final w = MediaQuery.sizeOf(context).width;
            _seekBy(pos.dx < w / 2 ? -10 : 10);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (ready) _video(c!),
              if (buffering && _error == null)
                const Center(child: CircularProgressIndicator()),
              ExcludeFocus(
                excluding: !_controls,
                child: IgnorePointer(
                  ignoring: !_controls,
                  child: AnimatedOpacity(
                    opacity: _controls ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: _controlsLayer(c),
                  ),
                ),
              ),
              if (_error != null) _errorBox(),
              if (_banner != null)
                Align(
                  alignment: const Alignment(0, -0.55),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(190),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(_banner!, style: const TextStyle(fontSize: 18)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _video(VideoPlayerController c) {
    final size = c.value.size;
    final w = size.width > 0 ? size.width : 1920.0;
    final h = size.height > 0 ? size.height : 1080.0;
    switch (_fitMode) {
      case 1:
        return SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(width: w, height: h, child: VideoPlayer(c)),
          ),
        );
      case 2:
        return SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(width: w, height: h, child: VideoPlayer(c)),
          ),
        );
      default:
        return Center(child: AspectRatio(aspectRatio: w / h, child: VideoPlayer(c)));
    }
  }

  String? _epgLine() {
    if (_epg.isEmpty) return null;
    final now = DateTime.now();
    EpgEntry? cur;
    EpgEntry? next;
    for (final e in _epg) {
      if (cur == null && !now.isBefore(e.start) && now.isBefore(e.end)) {
        cur = e;
      } else if (next == null && e.start.isAfter(now)) {
        next = e;
      }
    }
    final parts = <String>[];
    if (cur != null) parts.add('الآن: ${cur.title}  (${hm(cur.start)} - ${hm(cur.end)})');
    if (next != null) parts.add('التالي: ${next.title}  ${hm(next.start)}');
    return parts.isEmpty ? null : parts.join('     •     ');
  }

  Widget _controlsLayer(VideoPlayerController? c) {
    final ready = c != null && c.value.isInitialized;
    final playing = ready && c!.value.isPlaying;
    final epg = _isLive ? _epgLine() : null;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xDD000000), Color(0x00000000), Color(0x00000000), Color(0xDD000000)],
          stops: [0, 0.3, 0.65, 1],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              Row(
                children: [
                  const BackButton(),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        if (epg != null)
                          Text(epg,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: _fitLabels[_fitMode],
                    icon: Icon(_fitIcons[_fitMode]),
                    onPressed: _cycleFit,
                  ),
                  if (_isLive)
                    IconButton(
                      tooltip: 'المفضلة',
                      icon: Icon(
                        _state.isFav(_channel) ? Icons.star_rounded : Icons.star_border_rounded,
                        color: _state.isFav(_channel) ? Colors.amber : null,
                      ),
                      onPressed: () async {
                        await _state.toggleFav(_channel);
                        if (mounted) setState(() {});
                      },
                    ),
                ],
              ),
              const Spacer(),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      iconSize: 36,
                      tooltip: _isLive ? 'القناة السابقة' : 'رجوع 10 ثواني',
                      icon: Icon(_isLive ? Icons.skip_previous_rounded : Icons.replay_10_rounded),
                      onPressed: () {
                        _isLive ? _zap(-1) : _seekBy(-10);
                        _scheduleHide();
                      },
                    ),
                    const SizedBox(width: 28),
                    IconButton.filled(
                      focusNode: _playFocus,
                      iconSize: 46,
                      icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      onPressed: _togglePlay,
                    ),
                    const SizedBox(width: 28),
                    IconButton(
                      iconSize: 36,
                      tooltip: _isLive ? 'القناة التالية' : 'تقديم 10 ثواني',
                      icon: Icon(_isLive ? Icons.skip_next_rounded : Icons.forward_10_rounded),
                      onPressed: () {
                        _isLive ? _zap(1) : _seekBy(10);
                        _scheduleHide();
                      },
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (!_isLive && ready) _progressBar(c!.value),
              if (_isLive)
                const Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.circle, color: Colors.redAccent, size: 10),
                      SizedBox(width: 6),
                      Text('بث مباشر'),
                    ],
                  ),
                ),
              if (_hasNextEpisode)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: _nextEpisode,
                    icon: const Icon(Icons.skip_next_rounded),
                    label: const Text('الحلقة التالية'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _progressBar(VideoPlayerValue v) {
    final durMs = v.duration.inMilliseconds;
    final max = durMs <= 0 ? 1.0 : durMs.toDouble();
    final pos = _seeking
        ? _seekValue
        : v.position.inMilliseconds.clamp(0, durMs <= 0 ? 0 : durMs).toDouble();
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: [
          const SizedBox(width: 8),
          Text(fmtDuration(Duration(milliseconds: pos.toInt()))),
          Expanded(
            child: Slider(
              value: pos.clamp(0.0, max).toDouble(),
              max: max,
              onChangeStart: (x) {
                _hideTimer?.cancel();
                setState(() {
                  _seeking = true;
                  _seekValue = x;
                });
              },
              onChanged: (x) => setState(() => _seekValue = x),
              onChangeEnd: (x) {
                _c?.seekTo(Duration(milliseconds: x.toInt()));
                setState(() => _seeking = false);
                _scheduleHide();
              },
            ),
          ),
          Text(fmtDuration(v.duration)),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _errorBox() {
    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 56, color: Colors.redAccent),
          const SizedBox(height: 12),
          Text(_error ?? '', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                autofocus: true,
                onPressed: _retry,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
              if (_isLive)
                OutlinedButton.icon(
                  onPressed: () => _zap(1),
                  icon: const Icon(Icons.skip_next_rounded),
                  label: const Text('القناة التالية'),
                ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back),
                label: const Text('رجوع'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
