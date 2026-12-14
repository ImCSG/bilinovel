import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';

enum ReaderTheme { paper, sepia, green, night }

extension ReaderThemeX on ReaderTheme {
  String get label => switch (this) {
        ReaderTheme.paper => '纸白',
        ReaderTheme.sepia => '羊皮',
        ReaderTheme.green => '护眼',
        ReaderTheme.night => '夜间',
      };

  int get bg => switch (this) {
        ReaderTheme.paper => 0xFFF4F1E8,
        ReaderTheme.sepia => 0xFFF0E4CC,
        ReaderTheme.green => 0xFFDDE7D8,
        ReaderTheme.night => 0xFF16181A,
      };

  int get fg => switch (this) {
        ReaderTheme.night => 0xFFB9BDC2,
        _ => 0xFF1F1D18,
      };

  int get fgSoft => switch (this) {
        ReaderTheme.night => 0xFF7E858C,
        _ => 0xFF6F6A5E,
      };
}

class ReadingProgress {
  final int chapterId;
  final String chapterTitle;
  final int chapterIndex;
  final double fraction;
  final DateTime updatedAt;

  ReadingProgress({
    required this.chapterId,
    required this.chapterTitle,
    required this.chapterIndex,
    required this.fraction,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'chapterId': chapterId,
        'chapterTitle': chapterTitle,
        'chapterIndex': chapterIndex,
        'fraction': fraction,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory ReadingProgress.fromJson(Map<String, dynamic> json) =>
      ReadingProgress(
        chapterId: asInt(json['chapterId']),
        chapterTitle: asStr(json['chapterTitle']),
        chapterIndex: asInt(json['chapterIndex']),
        fraction: (json['fraction'] as num?)?.toDouble() ?? 0,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          asInt(json['updatedAt']),
        ),
      );
}

class AppState extends ChangeNotifier {
  AppState._(this._prefs);

  final SharedPreferences _prefs;
  final BilinovelApi api = BilinovelApi();

  late final Map<int, Novel> _shelf = {};
  late final Map<int, ReadingProgress> _progress = {};

  String get uname => _prefs.getString('uname') ?? '';
  bool get loggedIn => (api.token ?? '').isNotEmpty;
  Map<String, dynamic>? userInfo;

  // 阅读偏好
  double get fontScale => (_prefs.getDouble('fontScale') ?? 1.0).clamp(0.8, 1.5).toDouble();
  double get lineHeight => (_prefs.getDouble('lineHeight') ?? 1.85).clamp(1.4, 2.4).toDouble();
  ReaderTheme get readerTheme =>
      ReaderTheme.values[(_prefs.getInt('readerTheme') ?? 0).clamp(0, 3).toInt()];
  bool get useSans => _prefs.getBool('useSans') ?? false;

  List<Novel> get shelf =>
      _shelf.values.toList()..sort((a, b) {
        final ta = _progress[a.id]?.updatedAt.millisecondsSinceEpoch ?? 0;
        final tb = _progress[b.id]?.updatedAt.millisecondsSinceEpoch ?? 0;
        return tb.compareTo(ta);
      });

  static Future<AppState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final state = AppState._(prefs);
    state.api.token = prefs.getString('token');
    final shelfRaw = prefs.getString('shelf');
    if (shelfRaw != null && shelfRaw.isNotEmpty) {
      try {
        final list = jsonDecode(shelfRaw) as List;
        for (final item in list.whereType<Map>()) {
          final novel = Novel.fromJson(Map<String, dynamic>.from(item));
          if (novel.id > 0) state._shelf[novel.id] = novel;
        }
      } catch (_) {}
    }
    final progressRaw = prefs.getString('progress');
    if (progressRaw != null && progressRaw.isNotEmpty) {
      try {
        final map = jsonDecode(progressRaw) as Map;
        map.forEach((key, value) {
          final id = int.tryParse('$key');
          if (id != null && value is Map) {
            state._progress[id] =
                ReadingProgress.fromJson(Map<String, dynamic>.from(value));
          }
        });
      } catch (_) {}
    }
    if (state.loggedIn) {
      // 后台静默刷新用户信息，失败不影响启动
      try {
        await state.refreshUserInfo();
      } catch (_) {}
    }
    return state;
  }

  Novel? novelFromCache(int id) => _shelf[id];

  bool isOnShelf(int id) => _shelf.containsKey(id);

  Future<void> addToShelf(Novel novel) async {
    _shelf[novel.id] = novel;
    await _saveShelf();
  }

  Future<void> removeFromShelf(int id) async {
    _shelf.remove(id);
    await _saveShelf();
  }

  Future<void> _saveShelf() async {
    await _prefs.setString(
      'shelf',
      jsonEncode(_shelf.values.map((n) => n.toShelfJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> login(String uname, String pass) async {
    final token = await api.login(uname.trim(), pass);
    await _prefs.setString('token', token);
    await _prefs.setString('uname', uname.trim());
    userInfo = await api.getUserInfo();
    notifyListeners();
  }

  Future<void> refreshUserInfo() async {
    if (!loggedIn) return;
    final info = await api.getUserInfo();
    if (info != null) {
      userInfo = info;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await api.logout();
    api.token = null;
    userInfo = null;
    await _prefs.remove('token');
    await _prefs.remove('uname');
    notifyListeners();
  }

  int get progressCount => _progress.length;

  ReadingProgress? getProgress(int articleId) => _progress[articleId];

  Future<void> saveProgress(int articleId, ReadingProgress progress) async {
    _progress[articleId] = progress;
    await _prefs.setString(
      'progress',
      jsonEncode(_progress.map((k, v) => MapEntry('$k', v.toJson()))),
    );
    notifyListeners();
  }

  Future<void> setFontScale(double value) async {
    await _prefs.setDouble('fontScale', value.clamp(0.8, 1.5).toDouble());
    notifyListeners();
  }

  Future<void> setLineHeight(double value) async {
    await _prefs.setDouble('lineHeight', value.clamp(1.4, 2.4).toDouble());
    notifyListeners();
  }

  Future<void> setReaderTheme(ReaderTheme theme) async {
    await _prefs.setInt('readerTheme', theme.index);
    notifyListeners();
  }

  Future<void> setUseSans(bool value) async {
    await _prefs.setBool('useSans', value);
    notifyListeners();
  }
}

class ChapterCache {
  static final Map<String, ChapterContent> _memory = {};

  static String _key(int articleId, int chapterId) => '$articleId:$chapterId';

  static ChapterContent? get(int articleId, int chapterId) =>
      _memory[_key(articleId, chapterId)];

  static void put(int articleId, int chapterId, ChapterContent content) {
    _memory[_key(articleId, chapterId)] = content;
    if (_memory.length > 12) {
      _memory.remove(_memory.keys.first);
    }
  }
}


/// 向下提供全局 AppState。
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context, {bool listen = true}) {
    if (!listen) {
      final element = context.getElementForInheritedWidgetOfExactType<AppScope>();
      return (element!.widget as AppScope).notifier!;
    }
    return context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  }
}
