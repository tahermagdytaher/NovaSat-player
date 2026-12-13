import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../services/activation_service.dart';
import '../services/content_source.dart';

class AppState extends ChangeNotifier {
  late SharedPreferences _prefs;

  List<Playlist> playlists = [];
  String? activeId;
  String liveFormat = 'ts';

  /// يزيد عند تغيير الاشتراك أو تحديث المحتوى لإعادة بناء الشاشات
  int generation = 0;

  /// معرّف ثابت للجهاز (لحساب عدد الأجهزة في التفعيل)
  String deviceId = '';

  /// لو مش null: الاشتراك موقوف/منتهي والتطبيق مقفول بالرسالة دي
  String? lockMessage;

  final Map<String, MediaItem> _favs = {};
  final Map<String, HistoryEntry> _history = {};
  ContentSource? _source;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs.getString('playlists');
    if (raw != null) {
      try {
        playlists = (jsonDecode(raw) as List)
            .map((e) => Playlist.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        playlists = [];
      }
    }
    activeId = _prefs.getString('active');
    if (active == null && playlists.isNotEmpty) activeId = playlists.first.id;
    liveFormat = _prefs.getString('liveFormat') ?? 'ts';
    deviceId = _prefs.getString('deviceId') ?? '';
    if (deviceId.isEmpty) {
      final r = Random.secure();
      deviceId = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await _prefs.setString('deviceId', deviceId);
    }
    _loadUserData();
  }

  /// يتأكد من التفعيل مع سيرفر نوفا سات ويحدّث بيانات السيرفر لو اتغيرت
  Future<void> revalidate() async {
    final p = active;
    if (p == null || !p.managed || !ActivationService.enabled) return;
    try {
      final r = await ActivationService.activate(phone: p.phone, code: p.code, deviceId: deviceId);
      if (activeId != p.id) return;
      lockMessage = null;
      if (r.server != p.server || r.username != p.username || r.password != p.password) {
        final i = playlists.indexWhere((e) => e.id == p.id);
        if (i >= 0) {
          playlists[i] = p.copyWith(server: r.server, username: r.username, password: r.password);
          _source = null;
          generation++;
          await _savePlaylists();
        }
      }
      notifyListeners();
    } on ActivationDenied catch (e) {
      if (activeId != p.id) return;
      lockMessage = e.message;
      notifyListeners();
    } catch (_) {
      // مفيش إنترنت أو السيرفر واقع: نكمل بآخر بيانات محفوظة
    }
  }

  Playlist? get active {
    for (final p in playlists) {
      if (p.id == activeId) return p;
    }
    return null;
  }

  ContentSource? get source {
    final p = active;
    if (p == null) return null;
    return _source ??= ContentSource.create(p, liveFormat: liveFormat);
  }

  void touch() => notifyListeners();

  // ------------------------------------------------------------ playlists

  void _loadUserData() {
    _favs.clear();
    _history.clear();
    final id = activeId;
    if (id == null) return;
    final f = _prefs.getString('favs_$id');
    if (f != null) {
      try {
        for (final e in jsonDecode(f) as List) {
          final it = MediaItem.fromJson(Map<String, dynamic>.from(e as Map));
          _favs[it.key] = it;
        }
      } catch (_) {}
    }
    final h = _prefs.getString('hist_$id');
    if (h != null) {
      try {
        for (final e in jsonDecode(h) as List) {
          final it = HistoryEntry.fromJson(Map<String, dynamic>.from(e as Map));
          _history[it.key] = it;
        }
      } catch (_) {}
    }
  }

  Future<void> _savePlaylists() async {
    await _prefs.setString(
        'playlists', jsonEncode(playlists.map((e) => e.toJson()).toList()));
    final id = activeId;
    if (id != null) {
      await _prefs.setString('active', id);
    } else {
      await _prefs.remove('active');
    }
  }

  void _switched() {
    lockMessage = null;
    _source = null;
    generation++;
    _loadUserData();
  }

  Future<void> addPlaylist(Playlist p) async {
    playlists.add(p);
    activeId = p.id;
    _switched();
    await _savePlaylists();
    notifyListeners();
  }

  Future<void> setActive(String id) async {
    if (id == activeId) return;
    activeId = id;
    _switched();
    await _savePlaylists();
    notifyListeners();
    revalidate();
  }

  Future<void> removePlaylist(String id) async {
    playlists.removeWhere((p) => p.id == id);
    await _prefs.remove('favs_$id');
    await _prefs.remove('hist_$id');
    if (activeId == id) {
      activeId = playlists.isEmpty ? null : playlists.first.id;
      _switched();
    }
    await _savePlaylists();
    notifyListeners();
    revalidate();
  }

  Future<void> setLiveFormat(String f) async {
    liveFormat = f;
    _source = null;
    await _prefs.setString('liveFormat', f);
    notifyListeners();
  }

  void refreshContent() {
    _source?.clearCache();
    _source = null;
    generation++;
    notifyListeners();
  }

  // ------------------------------------------------------------ favorites

  bool isFav(MediaItem i) => _favs.containsKey(i.key);

  List<MediaItem> favorites(ContentType t) =>
      _favs.values.where((e) => e.type == t).toList();

  Future<void> toggleFav(MediaItem i) async {
    if (_favs.remove(i.key) == null) _favs[i.key] = i;
    notifyListeners();
    await _prefs.setString('favs_$activeId',
        jsonEncode(_favs.values.map((e) => e.toJson()).toList()));
  }

  // ------------------------------------------------------------ history

  HistoryEntry? progress(String key) => _history[key];

  List<HistoryEntry> get continueWatching {
    final l = _history.values
        .where((h) => h.progress > 0.02 && h.progress < 0.95)
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return l.take(30).toList();
  }

  Future<void> saveProgress(HistoryEntry h) async {
    _history[h.key] = h;
    if (_history.length > 300) {
      final sorted = _history.values.toList()
        ..sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
      for (final old in sorted.take(_history.length - 300)) {
        _history.remove(old.key);
      }
    }
    await _saveHistory();
  }

  Future<void> removeHistory(String key) async {
    _history.remove(key);
    notifyListeners();
    await _saveHistory();
  }

  Future<void> _saveHistory() => _prefs.setString('hist_$activeId',
      jsonEncode(_history.values.map((e) => e.toJson()).toList()));
}
