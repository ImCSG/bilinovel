import 'dart:async';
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

  /// 暗色模式下每种阅读背景对应的深色配色。
  int bgFor(bool dark) {
    if (!dark) return bg;
    return switch (this) {
      ReaderTheme.paper => 0xFF121110,
      ReaderTheme.sepia => 0xFF1B1610,
      ReaderTheme.green => 0xFF101712,
      ReaderTheme.night => 0xFF0B0C0D,
    };
  }

  int fgFor(bool dark) {
    if (!dark) return fg;
    return switch (this) {
      ReaderTheme.night => 0xFFB9BDC2,
      _ => 0xFFE3DFD5,
    };
  }

  int fgSoftFor(bool dark) {
    if (!dark) return fgSoft;
    return switch (this) {
      ReaderTheme.night => 0xFF7E858C,
      _ => 0xFF8F897D,
    };
  }
}

enum ReaderMode { scroll, horizontal, vertical }

extension ReaderModeX on ReaderMode {
  String get label => switch (this) {
    ReaderMode.scroll => '上下滚动',
    ReaderMode.horizontal => '左右翻页',
    ReaderMode.vertical => '上下翻页',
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

enum SyncStatus { idle, syncing, ok, error }

class AppState extends ChangeNotifier {
  AppState._(this._prefs);

  final SharedPreferences _prefs;
  final BilinovelApi api = BilinovelApi();

  late final Map<int, Novel> _shelf = {};
  late final Map<int, ReadingProgress> _progress = {};

  // ---- 云同步状态 ----
  static const int _progressDebounceMs = 3000;
  static const int _shelfDebounceMs = 600;

  /// articleid -> 云书架 caseid（删除远端条目时必需）。
  final Map<int, int> _caseIds = {};

  /// articleid -> 云书架 classid（更新进度时保留原分类）。
  final Map<int, int> _classIds = {};

  /// articleid -> 最近一次成功上传的本地进度时间戳（毫秒），避免重复上传。
  final Map<int, int> _uploadedMs = {};

  /// 本地已删除、等待同步到云端的 articleid（删除失败会在下次同步重试，避免远端条目复活）。
  final Set<int> _pendingDeletes = {};

  final Set<int> _pendingProgress = {};
  final Set<int> _pendingAdds = {};
  Timer? _progressTimer;
  Timer? _shelfTimer;

  SyncStatus _syncStatus = SyncStatus.idle;
  DateTime? _lastSyncAt;
  String? _syncError;

  Future<void>? _activeSync;
  bool _syncQueued = false;
  int _sessionEpoch = 0;
  String _syncStage = '';

  SyncStatus get syncStatus => _syncStatus;

  /// 同步进行中的阶段说明（如「拉取云书架」「上传 3/12」），用于界面展示。
  String get syncStage => _syncStage;
  DateTime? get lastSyncAt => _lastSyncAt;
  String? get syncError => _syncError;
  int? caseIdFor(int articleId) => _caseIds[articleId];
  int? classIdFor(int articleId) => _classIds[articleId];

  String get uname => _prefs.getString('uname') ?? '';
  bool get loggedIn => (api.token ?? '').isNotEmpty;
  Map<String, dynamic>? userInfo;

  int get uid => asInt(userInfo?['uid']);
  String get email => asStr(userInfo?['email']).trim();

  /// verify 的第 0 位表示邮箱是否已认证（与官方客户端一致）。
  bool get emailVerified => (asInt(userInfo?['verify']) & 1) == 1;

  int get avatarVersion => asInt(userInfo?['avatar']);

  int _avatarBust = 0;

  /// 头像地址。官方客户端规则：服务端 avatarUrl 优先，
  /// 为空时用 {uid/1000}/{uid}.jpg 拼出，并附 ?v=<avatar> 作为版本号。
  /// 本地换头像后再加一层时间戳，避免图片缓存不刷新。
  String? get avatarUrl {
    final info = userInfo;
    if (info == null || !loggedIn) return null;
    final id = uid;
    if (id <= 0) return null;
    var url = asStr(info['avatarUrl']).trim();
    url = url.replaceFirst(
      'https://www.bilinovel.com/',
      'https://api.readpai.com/',
    );
    url = url.replaceFirst(
      'https://www.linovelib.com/',
      'https://api.readpai.com/',
    );
    if (url.isEmpty) {
      final bucket = id ~/ 1000;
      url = 'https://api.readpai.com/files/system/avatar/$bucket/$id.jpg';
    }
    final version = avatarVersion;
    if (version > 0) {
      final parsed = Uri.tryParse(url);
      if (parsed != null) {
        url = parsed
            .replace(
              queryParameters: {...parsed.queryParameters, 'v': '$version'},
            )
            .toString();
      }
    }
    if (_avatarBust > 0)
      url += (url.contains('?') ? '&' : '?') + 't=$_avatarBust';
    return url;
  }

  /// 上传头像成功后调用：刷新版本号并让头像 URL 带上 bust 参数。
  void bumpAvatarCache() {
    _avatarBust++;
    notifyListeners();
  }

  // 阅读偏好
  double get fontScale =>
      (_prefs.getDouble('fontScale') ?? 1.0).clamp(0.8, 1.5).toDouble();
  double get lineHeight =>
      (_prefs.getDouble('lineHeight') ?? 1.85).clamp(1.4, 2.4).toDouble();
  ReaderTheme get readerTheme =>
      ReaderTheme.values[(_prefs.getInt('readerTheme') ?? 0)
          .clamp(0, 3)
          .toInt()];
  bool get useSans => _prefs.getBool('useSans') ?? false;
  ReaderMode get readerMode =>
      ReaderMode.values[(_prefs.getInt('readerMode') ?? 0).clamp(0, 2).toInt()];
  double get brightness =>
      (_prefs.getDouble('brightness') ?? 1.0).clamp(0.3, 1.0).toDouble();
  bool get tapToTurn => _prefs.getBool('tapToTurn') ?? true;

  /// 应用整体主题：跟随系统 / 亮色 / 暗色。
  AppThemeSetting get themeSetting =>
      AppThemeSetting.values[(_prefs.getInt('appTheme') ?? 0)
          .clamp(0, 2)
          .toInt()];

  TabFlipDirection get tabFlipDirection =>
      TabFlipDirection.values[(_prefs.getInt('tabFlip') ?? 0)
          .clamp(0, 2)
          .toInt()];

  List<Novel> get shelf => _shelf.values.toList()
    ..sort((a, b) {
      final ta = _progress[a.id]?.updatedAt.millisecondsSinceEpoch ?? 0;
      final tb = _progress[b.id]?.updatedAt.millisecondsSinceEpoch ?? 0;
      return tb.compareTo(ta);
    });

  static Future<AppState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final state = AppState._(prefs);
    await state.api.loadVersionCache();
    unawaited(state.api.checkVersionOnStartup());
    state.api.token = prefs.getString('token');
    state.api.onAuthExpired = () {
      unawaited(state._handleAuthExpired());
    };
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
            state._progress[id] = ReadingProgress.fromJson(
              Map<String, dynamic>.from(value),
            );
          }
        });
      } catch (_) {}
    }
    state._loadCloudState();
    if (state.loggedIn) {
      // 不阻塞首屏：并行静默刷新用户信息与后台云同步，失败均不影响启动
      unawaited(() async {
        try {
          await state.refreshUserInfo();
        } catch (_) {}
      }());
      unawaited(state.syncCloud());
    }
    return state;
  }

  Novel? novelFromCache(int id) => _shelf[id];

  bool isOnShelf(int id) => _shelf.containsKey(id);

  Future<void> addToShelf(Novel novel) async {
    _shelf[novel.id] = novel;
    await _saveShelf();
    if (_pendingDeletes.remove(novel.id)) {
      await _persistPendingDeletes();
    }
    if (!loggedIn) return;
    _pendingProgress.remove(novel.id);
    _pendingAdds.add(novel.id);
    _scheduleShelfFlush();
  }

  Future<void> removeFromShelf(int id) async {
    _shelf.remove(id);
    await _saveShelf();
    _pendingAdds.remove(id);
    _pendingProgress.remove(id);
    if (!loggedIn) return;
    _pendingDeletes.add(id);
    await _persistPendingDeletes();
    _scheduleShelfFlush();
  }

  Future<void> _saveShelf() async {
    await _prefs.setString(
      'shelf',
      jsonEncode(_shelf.values.map((n) => n.toShelfJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> _saveProgressToPrefs() async {
    await _prefs.setString(
      'progress',
      jsonEncode(_progress.map((k, v) => MapEntry('$k', v.toJson()))),
    );
  }

  Future<void> login(String uname, String pass) async {
    final trimmed = uname.trim();
    final oldUname = this.uname;
    final token = await api.login(trimmed, pass);
    await _prefs.setString('token', token);
    await _prefs.setString('uname', trimmed);
    _sessionEpoch++;
    _progressTimer?.cancel();
    _progressTimer = null;
    _shelfTimer?.cancel();
    _shelfTimer = null;
    _pendingProgress.clear();
    _pendingAdds.clear();
    if (oldUname.isNotEmpty && oldUname != trimmed) {
      // 同一设备切换账号：清掉上一个账号的映射/删除队列，本地书架保留
      _clearCloudAccountState();
      await _persistCloudMaps();
      await _persistPendingDeletes();
      await _prefs.remove('lastSyncAt');
    }
    _syncQueued = false;
    _syncStage = '';
    _syncStatus = SyncStatus.idle;
    _syncError = null;
    try {
      userInfo = await api.getUserInfo();
    } on ApiException {
      userInfo = null;
    }
    notifyListeners();
  }

  Future<void> _handleAuthExpired() async {
    if (loggedIn) return;
    userInfo = null;
    _sessionEpoch++;
    _syncStage = '';
    _syncStatus = SyncStatus.idle;
    _syncError = '登录已失效，请重新登录';
    try {
      await _prefs.remove('token');
      await _prefs.remove('uname');
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshUserInfo() async {
    if (!loggedIn) return;
    try {
      final info = await api.getUserInfo();
      if (info != null) {
        userInfo = info;
        notifyListeners();
      }
    } on ApiException catch (e) {
      if (e.isAuthError) {
        // _post 内已清空 token 并触发回调；这里兜底确保状态刷新
        await _handleAuthExpired();
      }
    }
  }

  Future<void> logout() async {
    await api.logout();
    _sessionEpoch++;
    api.token = null;
    userInfo = null;
    await _prefs.remove('token');
    await _prefs.remove('uname');
    _progressTimer?.cancel();
    _progressTimer = null;
    _shelfTimer?.cancel();
    _shelfTimer = null;
    _pendingProgress.clear();
    _pendingAdds.clear();
    _syncQueued = false;
    _syncStage = '';
    _syncStatus = SyncStatus.idle;
    _syncError = null;
    _clearCloudAccountState();
    await _persistCloudMaps();
    await _persistPendingDeletes();
    await _prefs.remove('lastSyncAt');
    notifyListeners();
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _shelfTimer?.cancel();
    super.dispose();
  }

  int get progressCount => _progress.length;

  ReadingProgress? getProgress(int articleId) => _progress[articleId];

  Future<void> saveProgress(int articleId, ReadingProgress progress) async {
    _progress[articleId] = progress;
    await _saveProgressToPrefs();
    notifyListeners();
    // 只同步书架中的书：bookcase/add 会把书加进云书架，未收藏的书不主动推。
    if (loggedIn && _shelf.containsKey(articleId)) {
      _pendingProgress.add(articleId);
      _scheduleProgressFlush();
    }
  }

  // ==================== 云书架同步 ====================

  /// 手动/全量同步：拉取远端书架并与本地合并，再把本地新增/较新进度上传。
  /// 不会抛出异常，结果通过 [syncStatus]/[syncError] 暴露，并通知监听者。
  Future<void> syncCloud() async {
    if (!loggedIn) {
      _syncStatus = SyncStatus.idle;
      _syncError = null;
      _syncStage = '';
      notifyListeners();
      return;
    }
    // 同一时间只允许一个同步循环。若已有同步在跑，排队等待它结束后再决定
    // 是否需要补跑一轮；绝不在已有 future 上无限等待。
    var restarts = 0;
    while (loggedIn) {
      final active = _activeSync;
      if (active != null) {
        _syncQueued = true;
        await active;
        if (_syncQueued && loggedIn && restarts < 4) {
          restarts++;
          continue;
        }
        break;
      }
      _syncQueued = false;
      late final Future<void> future;
      future = _runSyncLoop().whenComplete(() {
        if (identical(_activeSync, future)) _activeSync = null;
        if (_syncStatus == SyncStatus.syncing) {
          _syncStatus = SyncStatus.error;
          _syncError ??= '同步中断，请稍后重试';
        }
        _syncStage = '';
        notifyListeners();
      });
      _activeSync = future;
      try {
        await future;
      } catch (_) {
        // _syncOnce 内部已兜底，这里仅防止未捕获异常逃逸
        _syncStatus = SyncStatus.error;
        _syncError ??= '同步失败，请稍后重试';
        _syncStage = '';
        notifyListeners();
      }
      if (!_syncQueued || !loggedIn || restarts >= 4) break;
      restarts++;
    }
    if (_syncStatus == SyncStatus.syncing && _activeSync == null) {
      _syncStatus = SyncStatus.error;
      _syncError ??= '同步中断，请稍后重试';
      _syncStage = '';
      notifyListeners();
    }
  }

  /// 供 UI 手动同步调用；返回是否成功。
  Future<bool> syncNow() async {
    if (!loggedIn) return false;
    await syncCloud();
    return _syncStatus == SyncStatus.ok;
  }

  Future<void> _runSyncLoop() async {
    do {
      _syncQueued = false;
      await _syncOnce();
    } while (_syncQueued && loggedIn);
  }

  bool _isSameSession(int epoch) => loggedIn && epoch == _sessionEpoch;

  String _syncErrorText(Object e) {
    if (e is ApiException) {
      return e.isAuthError ? '登录已失效，请重新登录' : e.message;
    }
    return '同步失败，请稍后重试';
  }

  Future<void> _syncOnce() async {
    if (!loggedIn) return;
    final epoch = _sessionEpoch;
    _syncStatus = SyncStatus.syncing;
    _syncError = null;
    notifyListeners();
    var hadError = false;
    String? firstError;
    _syncStage = '拉取云书架';
    try {
      // 1. 拉取远端书架
      final remote = await api.getBookshelf();
      if (!_isSameSession(epoch)) return;
      final remoteById = <int, BookshelfItem>{};
      for (final item in remote) {
        if (item.articleId > 0) remoteById[item.articleId] = item;
      }
      _updateMappingsFrom(remote);

      // 2. 先处理挂起的远端删除，避免已删除的书被合并回来
      for (final id in _pendingDeletes.toList()) {
        if (_shelf.containsKey(id)) {
          _pendingDeletes.remove(id);
          continue;
        }
        try {
          final caseId = _caseIds[id] ?? remoteById[id]?.caseId ?? 0;
          if (caseId > 0) {
            await api.deleteFromBookshelf(caseId);
            if (!_isSameSession(epoch)) return;
          }
          _pendingDeletes.remove(id);
          _caseIds.remove(id);
          _classIds.remove(id);
          _uploadedMs.remove(id);
          remoteById.remove(id);
        } on ApiException catch (e) {
          if (!_isSameSession(epoch)) return;
          if (e.isAuthError) {
            _syncStatus = SyncStatus.error;
            _syncError = '登录已失效，请重新登录';
            notifyListeners();
            return;
          }
          hadError = true;
          firstError ??= _syncErrorText(e);
        } catch (e) {
          if (!_isSameSession(epoch)) return;
          hadError = true;
          firstError ??= _syncErrorText(e);
        }
      }

      // 3. 合并远端书架与本地书架/进度（同一 articleid：保留本地较新进度，补齐缺失书籍）
      var shelfChanged = false;
      var progressChanged = false;
      for (final item in remoteById.values) {
        final id = item.articleId;
        if (id <= 0 || _pendingDeletes.contains(id)) continue;
        final cloudNovel = item.toNovel();
        final localNovel = _shelf[id];
        if (localNovel == null) {
          _shelf[id] = cloudNovel;
          shelfChanged = true;
        } else {
          final merged = _mergeNovel(localNovel, cloudNovel);
          if (merged != null) {
            _shelf[id] = merged;
            shelfChanged = true;
          }
        }
        final cloudProgress = _progressFromItem(item);
        if (cloudProgress != null) {
          final localProgress = _progress[id];
          final cloudMs = cloudProgress.updatedAt.millisecondsSinceEpoch;
          if (localProgress == null) {
            _progress[id] = cloudProgress;
            progressChanged = true;
            if (cloudMs > (_uploadedMs[id] ?? 0)) _uploadedMs[id] = cloudMs;
          } else if (cloudMs > 0 &&
              cloudProgress.updatedAt.isAfter(localProgress.updatedAt)) {
            _progress[id] = cloudProgress;
            progressChanged = true;
            if (cloudMs > (_uploadedMs[id] ?? 0)) _uploadedMs[id] = cloudMs;
          }
        }
      }
      if (shelfChanged) {
        await _prefs.setString(
          'shelf',
          jsonEncode(_shelf.values.map((n) => n.toShelfJson()).toList()),
        );
      }
      if (progressChanged) {
        await _saveProgressToPrefs();
      }
      if (shelfChanged || progressChanged) notifyListeners();

      // 4. 上传本地新增条目和较新进度（并发上传，避免书多时卡很久）
      final uploads = <({Novel novel, BookshelfItem? remote})>[];
      for (final novel in _shelf.values.toList()) {
        if (_pendingDeletes.contains(novel.id)) continue;
        final remoteItem = remoteById[novel.id];
        final localProgress = _progress[novel.id];
        final uploaded = _uploadedMs[novel.id] ?? 0;
        final localMs = localProgress?.updatedAt.millisecondsSinceEpoch ?? 0;
        final shouldUpload =
            remoteItem == null || (localProgress != null && localMs > uploaded);
        if (!shouldUpload) continue;
        uploads.add((novel: novel, remote: remoteItem));
      }
      var needCaseIdRefresh = false;
      if (uploads.isNotEmpty) {
        _syncStage = '上传 0/${uploads.length}';
        notifyListeners();
        var next = 0;
        var done = 0;
        var authFailed = false;
        Future<void> worker() async {
          while (true) {
            if (!_isSameSession(epoch) || authFailed) return;
            if (next >= uploads.length) return;
            final item = uploads[next++];
            try {
              final returnedCaseId = await _pushBook(
                item.novel,
                epoch: epoch,
                remoteCaseId: item.remote?.caseId ?? 0,
              );
              if (!_isSameSession(epoch)) return;
              if (item.remote == null &&
                  returnedCaseId <= 0 &&
                  (_caseIds[item.novel.id] ?? 0) <= 0) {
                needCaseIdRefresh = true;
              }
            } on ApiException catch (e) {
              if (e.isAuthError) {
                authFailed = true;
                return;
              }
              if (_isSameSession(epoch)) {
                hadError = true;
                firstError ??= _syncErrorText(e);
              }
            } catch (e) {
              if (_isSameSession(epoch)) {
                hadError = true;
                firstError ??= _syncErrorText(e);
              }
            }
            done++;
            if (_isSameSession(epoch)) {
              _syncStage = '上传 $done/${uploads.length}';
              notifyListeners();
            }
          }
        }

        const concurrency = 4;
        final workers = <Future<void>>[];
        final n = uploads.length < concurrency ? uploads.length : concurrency;
        for (var i = 0; i < n; i++) {
          workers.add(worker());
        }
        await Future.wait(workers);
        if (!_isSameSession(epoch)) return;
        if (authFailed) {
          _syncStatus = SyncStatus.error;
          _syncError = '登录已失效，请重新登录';
          _syncStage = '';
          notifyListeners();
          return;
        }
      }

      // 5. 新增条目若未返回 caseid，再拉一次列表补齐映射（用于未来删除）
      _syncStage = '整理云端记录';
      if (needCaseIdRefresh && _isSameSession(epoch)) {
        try {
          final refreshed = await api.getBookshelf();
          if (_isSameSession(epoch)) _updateMappingsFrom(refreshed);
        } catch (_) {
          // 仅影响后续删除，不视为同步失败
        }
      }
      if (!_isSameSession(epoch)) return;

      // 清理已在本次同步中上传的待推送进度
      _pendingProgress.removeWhere((id) {
        final p = _progress[id];
        final up = _uploadedMs[id];
        if (p == null) return true;
        if (up == null) return false;
        return p.updatedAt.millisecondsSinceEpoch <= up;
      });
      if (_pendingProgress.isNotEmpty) _scheduleProgressFlush();

      await _persistCloudMaps();
      await _persistPendingDeletes();

      if (hadError) {
        _syncStatus = SyncStatus.error;
        _syncError = firstError ?? '部分内容同步失败，请稍后重试';
        notifyListeners();
      } else {
        _syncStatus = SyncStatus.ok;
        _syncError = null;
        _lastSyncAt = DateTime.now();
        await _prefs.setInt('lastSyncAt', _lastSyncAt!.millisecondsSinceEpoch);
        notifyListeners();
      }
    } on ApiException catch (e) {
      if (!_isSameSession(epoch)) return;
      _syncStatus = SyncStatus.error;
      _syncError = e.isAuthError ? '登录已失效，请重新登录' : _syncErrorText(e);
      notifyListeners();
    } catch (e) {
      if (!_isSameSession(epoch)) return;
      _syncStatus = SyncStatus.error;
      _syncError = _syncErrorText(e);
      notifyListeners();
    }
  }

  void _scheduleShelfFlush() {
    if (!loggedIn) return;
    _shelfTimer?.cancel();
    _shelfTimer = Timer(const Duration(milliseconds: _shelfDebounceMs), () {
      _shelfTimer = null;
      unawaited(_flushShelfOps());
    });
  }

  void _scheduleProgressFlush() {
    if (!loggedIn) return;
    _progressTimer?.cancel();
    _progressTimer = Timer(
      const Duration(milliseconds: _progressDebounceMs),
      () {
        _progressTimer = null;
        unawaited(_flushProgress());
      },
    );
  }

  Future<void> _flushShelfOps() async {
    if (!loggedIn) return;
    if (_activeSync != null) {
      _scheduleShelfFlush();
      return;
    }
    final epoch = _sessionEpoch;
    final deletes = _pendingDeletes.toList();
    final adds = _pendingAdds.toList();
    _pendingAdds.clear();
    var hadError = false;
    String? firstError;
    for (final id in deletes) {
      if (!_isSameSession(epoch)) return;
      if (!_pendingDeletes.contains(id)) continue;
      if (_shelf.containsKey(id)) {
        _pendingDeletes.remove(id);
        continue;
      }
      try {
        await _deleteCloudFor(id, epoch: epoch);
        if (!_isSameSession(epoch)) return;
        _pendingDeletes.remove(id);
        await _persistPendingDeletes();
      } on ApiException catch (e) {
        if (!_isSameSession(epoch)) return;
        if (e.isAuthError) {
          _syncStatus = SyncStatus.error;
          _syncError = '登录已失效，请重新登录';
          notifyListeners();
          return;
        }
        hadError = true;
        firstError ??= _syncErrorText(e);
      } catch (e) {
        if (!_isSameSession(epoch)) return;
        hadError = true;
        firstError ??= _syncErrorText(e);
      }
    }
    for (final id in adds) {
      if (!_isSameSession(epoch)) return;
      final novel = _shelf[id];
      if (novel == null) continue;
      try {
        await _pushBook(novel, epoch: epoch);
        if (!_isSameSession(epoch)) return;
      } on ApiException catch (e) {
        if (!_isSameSession(epoch)) return;
        if (e.isAuthError) {
          _syncStatus = SyncStatus.error;
          _syncError = '登录已失效，请重新登录';
          notifyListeners();
          return;
        }
        hadError = true;
        firstError ??= _syncErrorText(e);
      } catch (e) {
        if (!_isSameSession(epoch)) return;
        hadError = true;
        firstError ??= _syncErrorText(e);
      }
    }
    if (!_isSameSession(epoch)) return;
    await _persistCloudMaps();
    await _persistPendingDeletes();
    if (!_isSameSession(epoch)) return;
    if (hadError) {
      _syncStatus = SyncStatus.error;
      _syncError = firstError ?? '同步失败，请稍后重试';
    } else {
      _syncStatus = SyncStatus.ok;
      _syncError = null;
      _lastSyncAt = DateTime.now();
      await _prefs.setInt('lastSyncAt', _lastSyncAt!.millisecondsSinceEpoch);
    }
    notifyListeners();
  }

  Future<void> _flushProgress() async {
    if (!loggedIn) {
      _pendingProgress.clear();
      return;
    }
    if (_activeSync != null) {
      _scheduleProgressFlush();
      return;
    }
    final epoch = _sessionEpoch;
    final ids = _pendingProgress.toList();
    _pendingProgress.clear();
    ids.removeWhere((id) => !_shelf.containsKey(id));
    if (ids.isEmpty) return;
    _syncStatus = SyncStatus.syncing;
    _syncError = null;
    notifyListeners();
    var hadError = false;
    String? firstError;
    for (final id in ids) {
      if (!_isSameSession(epoch)) return;
      final novel = _shelf[id];
      if (novel == null) continue;
      final progress = _progress[id];
      final uploaded = _uploadedMs[id];
      if (progress == null ||
          (uploaded != null &&
              progress.updatedAt.millisecondsSinceEpoch <= uploaded)) {
        // 已被全量同步或新增流程上传过，跳过重复请求
        continue;
      }
      try {
        await _pushBook(novel, epoch: epoch);
        if (!_isSameSession(epoch)) return;
      } on ApiException catch (e) {
        if (!_isSameSession(epoch)) return;
        if (e.isAuthError) {
          _syncStatus = SyncStatus.error;
          _syncError = '登录已失效，请重新登录';
          notifyListeners();
          return;
        }
        hadError = true;
        firstError ??= _syncErrorText(e);
      } catch (e) {
        if (!_isSameSession(epoch)) return;
        hadError = true;
        firstError ??= _syncErrorText(e);
      }
    }
    await _persistCloudMaps();
    if (!_isSameSession(epoch)) return;
    if (hadError) {
      _syncStatus = SyncStatus.error;
      _syncError = firstError ?? '同步失败，请稍后重试';
    } else {
      _syncStatus = SyncStatus.ok;
      _syncError = null;
      _lastSyncAt = DateTime.now();
      await _prefs.setInt('lastSyncAt', _lastSyncAt!.millisecondsSinceEpoch);
    }
    notifyListeners();
  }

  Future<int> _pushBook(Novel novel, {int? epoch, int remoteCaseId = 0}) async {
    final expected = epoch ?? _sessionEpoch;
    final progress = _progress[novel.id];
    final chapterId = progress?.chapterId ?? 0;
    final chapterName = progress?.chapterTitle ?? '';
    final chapterOrder = progress == null ? 0 : progress.chapterIndex + 1;
    var caseId = _caseIds[novel.id] ?? remoteCaseId;

    if (caseId > 0) {
      // 已在云书架：只更新阅读进度
      if (progress != null) {
        await api.updateProgress(
          caseId: caseId,
          chapterId: chapterId,
          chapterName: chapterName,
          chapterOrder: chapterOrder,
        );
      }
    } else {
      caseId = await api.addToBookshelf(
        articleId: novel.id,
        articleName: novel.title,
        classId: _classIds[novel.id] ?? 0,
        chapterId: chapterId,
        chapterName: chapterName,
        chapterOrder: chapterOrder,
        pageId: 0,
      );
      if (!loggedIn || expected != _sessionEpoch) return 0;
      if (caseId > 0) _caseIds[novel.id] = caseId;
      // 新加入的书若已有进度，补一次进度更新（不阻塞成功判定）
      if (caseId > 0 && progress != null) {
        try {
          await api.updateProgress(
            caseId: caseId,
            chapterId: chapterId,
            chapterName: chapterName,
            chapterOrder: chapterOrder,
          );
        } on ApiException catch (e) {
          if (e.isAuthError) rethrow;
          // 进度更新失败不算添加失败，下次同步会重试
        }
      }
    }
    if (!loggedIn || expected != _sessionEpoch) return 0;
    if (progress != null) {
      _uploadedMs[novel.id] = progress.updatedAt.millisecondsSinceEpoch;
    } else {
      _uploadedMs[novel.id] = DateTime.now().millisecondsSinceEpoch;
    }
    await _persistCloudMaps();
    return caseId;
  }

  Future<void> _deleteCloudFor(int articleId, {int? epoch}) async {
    final expected = epoch ?? _sessionEpoch;
    var caseId = _caseIds[articleId] ?? 0;
    if (caseId <= 0) {
      // 本地可能还没保存 caseid：拉一次列表补齐映射
      final list = await api.getBookshelf();
      if (!loggedIn || expected != _sessionEpoch) return;
      _updateMappingsFrom(list);
      caseId = _caseIds[articleId] ?? 0;
    }
    if (caseId > 0) {
      await api.deleteFromBookshelf(caseId);
      if (!loggedIn || expected != _sessionEpoch) return;
    }
    _caseIds.remove(articleId);
    _classIds.remove(articleId);
    _uploadedMs.remove(articleId);
    await _persistCloudMaps();
  }

  void _updateMappingsFrom(List<BookshelfItem> items) {
    for (final item in items) {
      if (item.articleId <= 0) continue;
      if (item.caseId > 0) _caseIds[item.articleId] = item.caseId;
      _classIds[item.articleId] = item.classId;
    }
  }

  ReadingProgress? _progressFromItem(BookshelfItem item) {
    if (!item.hasProgress) return null;
    final chapterId = item.chapterId > 0 ? item.chapterId : item.lastChapterId;
    final title = item.chapterName.isNotEmpty
        ? item.chapterName
        : item.lastChapter;
    final order = item.chapterOrder > 0 ? item.chapterOrder : 0;
    final fraction = item.progress.clamp(0, 100) / 100.0;
    return ReadingProgress(
      chapterId: chapterId,
      chapterTitle: title,
      chapterIndex: order > 0 ? order - 1 : 0,
      fraction: fraction,
      updatedAt: item.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Novel? _mergeNovel(Novel local, Novel cloud) {
    final title = local.title.isNotEmpty ? local.title : cloud.title;
    final author = local.author.isNotEmpty && local.author != '佚名'
        ? local.author
        : cloud.author;
    final cover = local.cover.isNotEmpty ? local.cover : cloud.cover;
    final intro = local.intro.isNotEmpty ? local.intro : cloud.intro;
    final words = local.words > 0 ? local.words : cloud.words;
    final lastUpdate = local.lastUpdate.isNotEmpty
        ? local.lastUpdate
        : cloud.lastUpdate;
    final lastChapter = local.lastChapter.isNotEmpty
        ? local.lastChapter
        : cloud.lastChapter;
    final changed =
        title != local.title ||
        author != local.author ||
        cover != local.cover ||
        intro != local.intro ||
        words != local.words ||
        lastUpdate != local.lastUpdate ||
        lastChapter != local.lastChapter;
    if (!changed) return null;
    return Novel(
      id: local.id,
      title: title,
      author: author,
      cover: cover,
      intro: intro,
      tags: local.tags,
      finished: local.finished,
      words: words,
      lastUpdate: lastUpdate,
      lastVolume: local.lastVolume,
      lastChapter: lastChapter,
      rating: local.rating,
      ratingCount: local.ratingCount,
    );
  }

  // ---- 云同步状态持久化 ----

  void _clearCloudAccountState() {
    _caseIds.clear();
    _classIds.clear();
    _uploadedMs.clear();
    _pendingDeletes.clear();
    _syncStatus = SyncStatus.idle;
    _syncError = null;
    _lastSyncAt = null;
  }

  void _loadCloudState() {
    final last = _prefs.getInt('lastSyncAt');
    if (last != null && last > 0) {
      _lastSyncAt = DateTime.fromMillisecondsSinceEpoch(last);
    }
    _readIntMapPref('bookcaseCaseIds', _caseIds);
    _readIntMapPref('bookcaseClassIds', _classIds);
    _readIntMapPref('syncUploaded', _uploadedMs);
    final raw = _prefs.getString('syncPendingDeletes');
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final e in decoded) {
            final id = asInt(e);
            if (id > 0) _pendingDeletes.add(id);
          }
        }
      } catch (_) {}
    }
  }

  void _readIntMapPref(String key, Map<int, int> out) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          final id = int.tryParse('$k');
          if (id != null && id > 0) out[id] = asInt(v);
        });
      }
    } catch (_) {}
  }

  Future<void> _writeIntMapPref(String key, Map<int, int> map) async {
    try {
      await _prefs.setString(
        key,
        jsonEncode(map.map((k, v) => MapEntry('$k', v))),
      );
    } catch (_) {}
  }

  Future<void> _persistCloudMaps() async {
    await _writeIntMapPref('bookcaseCaseIds', _caseIds);
    await _writeIntMapPref('bookcaseClassIds', _classIds);
    await _writeIntMapPref('syncUploaded', _uploadedMs);
  }

  Future<void> _persistPendingDeletes() async {
    try {
      await _prefs.setString(
        'syncPendingDeletes',
        jsonEncode(_pendingDeletes.toList()),
      );
    } catch (_) {}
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

  Future<void> setReaderMode(ReaderMode mode) async {
    await _prefs.setInt('readerMode', mode.index);
    notifyListeners();
  }

  Future<void> setBrightness(double value) async {
    await _prefs.setDouble('brightness', value.clamp(0.3, 1.0).toDouble());
    notifyListeners();
  }

  Future<void> setTapToTurn(bool value) async {
    await _prefs.setBool('tapToTurn', value);
    notifyListeners();
  }

  Future<void> setThemeSetting(AppThemeSetting value) async {
    await _prefs.setInt('appTheme', value.index);
    notifyListeners();
  }

  Future<void> setTabFlipDirection(TabFlipDirection value) async {
    await _prefs.setInt('tabFlip', value.index);
    notifyListeners();
  }

  /// 系统亮暗变化时通知所有订阅页面刷新主题。
  void refreshTheme() => notifyListeners();
}

/// 应用主题偏好。
enum AppThemeSetting {
  system('跟随系统'),
  light('浅色'),
  dark('深色');

  const AppThemeSetting(this.label);
  final String label;
}

/// 底栏切换的翻页方向。auto 按标签顺序自适应：向右切换从右翻，向左切换从左翻。
enum TabFlipDirection {
  auto('自动', '自动适应：向右切换标签时书页从右翻过，向左切换时从左翻过。'),
  left('左翻', '左翻：切换标签时书页从右向左翻过。'),
  right('右翻', '右翻：切换标签时书页从左向右翻过。');

  const TabFlipDirection(this.label, this.description);
  final String label;
  final String description;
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
      final element = context
          .getElementForInheritedWidgetOfExactType<AppScope>();
      return (element!.widget as AppScope).notifier!;
    }
    return context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  }
}
