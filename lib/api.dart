import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'models.dart';

class ApiException implements Exception {
  final int code;
  final String message;

  ApiException(this.code, this.message);

  bool get isAuthError => code == 401;

  @override
  String toString() => message;
}

/// 哔哩轻小说官方 App 接口的最小客户端（参考 bilireader 的逆向文档）。
/// 所有请求都直接发往 api.readpai.com，不经过任何第三方服务器。
class BilinovelApi {
  static const String baseUrl = 'https://api.readpai.com/phone/api/';
  static const String _appVersionCode = '79';
  static const String _appVersionName = '1.9.6';
  static const String _packageName = 'com.linovelib.bilinovel';

  static const Map<String, String> imageHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36',
    'Referer': 'https://www.bilinovel.net/',
  };

  /// 头像图片走同一图床，官方客户端加载时附带站点 Referer 与浏览器 UA。
  static const Map<String, String> avatarHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36',
    'Referer': 'https://www.linovelib.com/',
    'Accept': 'image/webp,image/apng,image/*,*/*;q=0.9',
    'Accept-Language': 'zh-CN,zh;q=0.9',
  };

  static const Map<String, String> _headers = {
    'App-Version-Code': _appVersionCode,
    'App-Version-Name': _appVersionName,
    'X-App-Package-Name': _packageName,
    'Accept-Language': 'zh-CN',
    'User-Agent': 'okhttp/4.9.3',
    'Content-Type': 'application/json',
  };

  String? token;

  Map<String, String> get _requestHeaders => {
        ..._headers,
        if (token != null && token!.isNotEmpty) 'Authorization': token!,
      };

  Future<dynamic> _post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    Uri uri = Uri.parse('$baseUrl$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }
    http.Response resp;
    try {
      resp = await http
          .post(
            uri,
            headers: _requestHeaders,
            body: jsonEncode(body ?? <String, dynamic>{}),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw ApiException(-1, '网络超时，请检查网络后重试');
    } catch (_) {
      throw ApiException(-1, '网络连接失败，请检查网络后重试');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(resp.bodyBytes));
    } catch (_) {
      throw _decodeError(resp);
    }
    if (decoded is! Map) {
      throw ApiException(-1, '服务返回异常，请稍后重试');
    }
    final code = asInt(decoded['code'], -1);
    final msg = asStr(decoded['msg'], '请求失败').trim();
    if (code != 200) {
      throw ApiException(code, msg.isEmpty ? '请求失败（$code）' : msg);
    }
    return decoded['data'];
  }

  ApiException _decodeError(http.Response resp) {
    if (resp.statusCode == 403) {
      return ApiException(403, '请求被站点拒绝，请稍后重试');
    }
    if (resp.statusCode == 401) {
      return ApiException(401, '登录状态已失效，请重新登录');
    }
    return ApiException(-1, '服务返回异常（HTTP ${resp.statusCode}）');
  }

  List<Novel> _novelList(dynamic data) {
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => Novel.fromJson(Map<String, dynamic>.from(e)))
        .where((n) => n.id > 0 && n.title.isNotEmpty)
        .toList();
  }

  /// 首页轮播（只包含 articleid / coverImg / describe，用于补充封面）。
  Future<List<Map<String, dynamic>>> getCarousel() async {
    final data = await _post('client/bilinovel/novel/getCarousel');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// 排行榜：type 0 今日推荐 / 1 点击 / 2 新书 / 3 完结 / 4 鲜花 / 5 收藏 / 6 推荐 / 7 更新
  Future<List<Novel>> getRanking({
    int type = 0,
    int page = 1,
    int limit = 10,
    String? period,
  }) async {
    final data = await _post(
      'client/bilinovel/novel/getRanking',
      body: {
        'page': page,
        'limit': limit,
        'type': type,
        if (period != null) 'period': period,
      },
    );
    return _novelList(data);
  }

  Future<List<Novel>> getWeekHot({int page = 1, int limit = 10}) async {
    final data = await _post(
      'client/bilinovel/novel/getweekhot',
      body: {'page': page, 'limit': limit},
    );
    return _novelList(data);
  }

  Future<Novel> getNovelInfo(int articleId) async {
    final data = await _post(
      'client/bilinovel/novel/getNovelInfo',
      query: {'countVisit': '1'},
      body: {'articleid': articleId},
    );
    if (data is! Map) throw ApiException(-1, '书籍信息为空');
    return Novel.fromJson(Map<String, dynamic>.from(data));
  }

  Future<BookCatalog> getCatalog(int articleId) async {
    final data = await _post(
      'client/bilinovel/novel/getchapter',
      body: {'articleid': articleId},
    );
    final volumes = <Volume>[];
    final flat = <Chapter>[];
    final rawVolumes = (data is Map ? data['chapters'] : null) as List? ?? [];
    for (final raw in rawVolumes) {
      if (raw is! Map) continue;
      final volId = asInt(raw['chapterid']);
      final volTitle = asStr(raw['chaptername'], '正文').trim();
      final list = raw['chapterList'] as List?;
      if (list != null && list.isNotEmpty) {
        final chapters = <Chapter>[];
        for (final item in list) {
          if (item is! Map) continue;
          final ch = Chapter.fromJson(Map<String, dynamic>.from(item));
          if (ch.id > 0) {
            chapters.add(ch);
            flat.add(ch);
          }
        }
        if (chapters.isNotEmpty) {
          volumes.add(Volume(id: volId, title: volTitle, chapters: chapters));
        }
      } else {
        // 没有 chapterList 的条目本身就是章节
        final ch = Chapter.fromJson(Map<String, dynamic>.from(raw));
        if (ch.id > 0) {
          flat.add(ch);
          if (volumes.isEmpty || volumes.last.title != '正文') {
            volumes.add(Volume(id: volId, title: '正文', chapters: [ch]));
          } else {
            volumes.last.chapters.add(ch);
          }
        }
      }
    }
    return BookCatalog(volumes, flat);
  }

  Future<ChapterContent> getChapterText(int articleId, int chapterId) async {
    final data = await _post(
      'client/bilinovel/novel/getNovelText',
      query: {'articleid': '$articleId', 'chapterid': '$chapterId'},
    );
    if (data is! Map) throw ApiException(-1, '章节内容为空');
    return ChapterContent.fromJson(Map<String, dynamic>.from(data));
  }

  Future<List<Novel>> search({
    String? keyword,
    String? tagName,
    int page = 1,
    int size = 20,
  }) async {
    final data = await _post(
      'client/bilinovel/novel/searchNovel',
      query: {'pageNum': '$page', 'pageSize': '$size'},
      body: {
        if (keyword != null && keyword.trim().isNotEmpty)
          'searchKey': keyword.trim(),
        if (tagName != null && tagName.trim().isNotEmpty)
          'tagName': tagName.trim(),
      },
    );
    return _novelList(data);
  }

  Future<List<String>> getTags() async {
    final data = await _post('client/bilinovel/novel/tags');
    if (data is! List) return const [];
    return data.map((e) => asStr(e).trim()).where((e) => e.isNotEmpty).toList();
  }

  /// 登录：先取 challenge，再用 md5(challenge|uname|pass|nonce|timestamp) 作为 proof。
  Future<String> login(String uname, String pass) async {
    final challengeData = await _post(
      'client/bilinovel/user/login/challenge',
      body: {'uname': uname},
    );
    if (challengeData is! Map) throw ApiException(-1, '无法获取登录凭证');
    final challenge = asStr(challengeData['challenge']);
    final challengeId = asStr(challengeData['challengeId']);
    if (challenge.isEmpty || challengeId.isEmpty) {
      throw ApiException(-1, '无法获取登录凭证');
    }
    final nonce = _uuidV4NoDash();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final proof = crypto.md5
        .convert(utf8.encode('$challenge|$uname|$pass|$nonce|$timestamp'))
        .toString();
    final loginData = await _post(
      'client/bilinovel/user/login',
      body: {
        'uname': uname,
        'pass': pass,
        'challengeId': challengeId,
        'proof': proof,
        'nonce': nonce,
        'timestamp': timestamp,
      },
    );
    if (loginData is! Map) throw ApiException(-1, '登录失败');
    final newToken = asStr(loginData['token']);
    if (newToken.isEmpty) throw ApiException(-1, '登录失败：未返回凭证');
    token = newToken;
    return newToken;
  }

  /// 用户信息（登录后可用）；失败返回 null。
  Future<Map<String, dynamic>?> getUserInfo() async {
    try {
      final data = await _post('client/bilinovel/user/getuserInfo');
      if (data is Map) return Map<String, dynamic>.from(data);
    } catch (_) {
      // 忽略：仅用于展示昵称
    }
    return null;
  }

  /// 邮箱认证：发送 6 位验证码到账号绑定邮箱（需登录）。
  /// 返回服务端给出的重发间隔（resendAfter，秒），缺省 60。
  Future<int> sendEmailVerificationCode() async {
    final data =
        await _post('client/bilinovel/user/email-verification/code/send');
    if (data is Map) {
      final resend = asInt(data['resendAfter'], 60);
      if (resend > 0) return resend;
    }
    return 60;
  }

  /// 邮箱认证：提交 6 位验证码（需登录）。成功即通过认证。
  Future<void> confirmEmailVerificationCode(String code) async {
    await _post(
      'client/bilinovel/user/email-verification/code/confirm',
      body: {'code': code.trim()},
    );
  }

  /// 官方 App 对上传类接口加 HMAC-SHA256 请求签名（BNUP2 方案）。
  /// 服务端缺少该签名会返回 403 “上传请求缺少App签名”。
  static const String _uploadSigningSecret =
      'bn-up-sig-v2-7Kq9XzR4mP1sLwE6vH8dNcYbA0fT';

  Map<String, String> _uploadSignatureHeaders(
    String method,
    String appPath, {
    String query = '',
    required String token,
  }) {
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final random = Random.secure();
    const hex = '0123456789abcdef';
    final nonce =
        List.generate(32, (_) => hex[random.nextInt(16)]).join();
    final payload = 'BNUP2\n${method.toUpperCase()}\n$appPath\n$query\n'
        '$timestamp\n$nonce\n$token';
    final signature = crypto.Hmac(crypto.sha256, utf8.encode(_uploadSigningSecret))
        .convert(utf8.encode(payload))
        .toString();
    return {
      'X-App-Upload-Timestamp': timestamp,
      'X-App-Upload-Nonce': nonce,
      'X-App-Upload-Signature': signature,
    };
  }

  /// 上传头像（需登录）。官方客户端用 multipart 表单，
  /// 字段名 `avatar`、文件名 `avatar.jpg`、内容类型 image/jpeg。
  /// 接口额外要求 X-App-Upload-Timestamp / Nonce / Signature 三个签名头。
  /// 返回 {avatar, avatarUrl}。
  Future<Map<String, dynamic>> uploadAvatar(Uint8List bytes) async {
    if (token == null || token!.isEmpty) {
      throw ApiException(401, '请先登录');
    }
    final uri = Uri.parse('${baseUrl}client/bilinovel/user/avatar/upload');
    final headers = _requestHeaders..remove('Content-Type');
    headers.addAll(_uploadSignatureHeaders(
      'POST',
      '/client/bilinovel/user/avatar/upload',
      token: token!,
    ));
    final req = http.MultipartRequest('POST', uri)
      ..headers.addAll(headers)
      ..files.add(http.MultipartFile.fromBytes(
        'avatar',
        bytes,
        filename: 'avatar.jpg',
        contentType: MediaType('image', 'jpeg'),
      ));
    http.Response resp;
    try {
      resp = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 60)),
      );
    } on TimeoutException {
      throw ApiException(-1, '上传超时，请检查网络后重试');
    } catch (_) {
      throw ApiException(-1, '上传失败，请检查网络后重试');
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(resp.bodyBytes));
    } catch (_) {
      throw _decodeError(resp);
    }
    if (decoded is! Map) throw ApiException(-1, '服务返回异常，请稍后重试');
    final code = asInt(decoded['code'], -1);
    final msg = asStr(decoded['msg'], '上传失败').trim();
    if (code != 200) throw ApiException(code, msg.isEmpty ? '上传失败' : msg);
    final data = decoded['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }

  /// 云书架列表：classid -1=全部 0=正在阅读 1=新书关注 2=以后再看
  /// 3=已经看完 4=看不下去 5=经典作品；sortorder 可取 lastupdate/joindate/lastvisit。
  Future<List<BookshelfItem>> getBookshelf({
    int classId = -1,
    String sortOrder = 'lastupdate',
  }) async {
    final data = await _post(
      'client/bilinovel/bookcase/list',
      body: {'classid': classId, 'sortorder': sortOrder},
    );
    dynamic raw = data;
    if (raw is Map) {
      raw = raw['list'] ??
          raw['data'] ??
          raw['items'] ??
          raw['bookcase'] ??
          raw['books'];
    }
    if (raw is! List) return const [];
    final result = <BookshelfItem>[];
    for (final e in raw) {
      if (e is! Map) continue;
      try {
        final item = BookshelfItem.fromJson(Map<String, dynamic>.from(e));
        if (item.articleId > 0) result.add(item);
      } catch (_) {
        // 单条解析失败不影响其他条目
      }
    }
    return result;
  }

  /// 添加书架条目或更新阅读进度（官方接口为 upsert，未登录/已存在等错误做兼容）。
  /// 返回后端回传的 caseid（可用于后续删除）；没有回传时返回 0。
  Future<int> addToBookshelf({
    required int articleId,
    required String articleName,
    int classId = 0,
    int chapterId = 0,
    String chapterName = '',
    int chapterOrder = 0,
    int pageId = 0,
    int progress = 0,
  }) async {
    final safeProgress = progress.clamp(0, 100).toInt();
    final body = <String, dynamic>{
      'articleid': articleId,
      'articlename': articleName.trim(),
      'classid': classId,
      'progress': safeProgress,
      if (chapterId > 0) 'chapterid': chapterId,
      if (chapterName.trim().isNotEmpty) 'chaptername': chapterName.trim(),
      if (chapterOrder > 0) 'chapterorder': chapterOrder,
      if (pageId > 0) 'pageid': pageId,
    };
    try {
      final data = await _post('client/bilinovel/bookcase/add', body: body);
      return _extractCaseId(data);
    } on ApiException catch (e) {
      if (e.isAuthError) rethrow;
      final msg = e.message.toLowerCase();
      if (e.code == 409 ||
          msg.contains('已存在') ||
          msg.contains('已在书架') ||
          msg.contains('already') ||
          msg.contains('exist')) {
        // 已存在视为成功（兼容非 upsert 的后端）
        return 0;
      }
      rethrow;
    }
  }

  /// 删除云书架条目（需要 caseid，来自书架列表）。
  Future<void> deleteFromBookshelf(int caseId) async {
    if (caseId <= 0) return;
    await _post('client/bilinovel/bookcase/delete', body: {'caseid': caseId});
  }

  /// 查询某本书是否在云书架中；解析失败或非登录错误保守返回 false。
  Future<bool> checkBookshelf(int articleId) async {
    try {
      final data = await _post(
        'client/bilinovel/bookcase/check',
        body: {'articleid': articleId},
      );
      return _parseCheckResult(data);
    } on ApiException catch (e) {
      if (e.isAuthError) rethrow;
      return false;
    }
  }

  static bool _parseCheckResult(dynamic data) {
    if (data == null) return false;
    if (data is bool) return data;
    if (data is num) return data != 0;
    if (data is String) {
      final s = data.trim().toLowerCase();
      if (s.isEmpty) return false;
      if (s == 'true' || s == '1' || s == 'yes' || s == 'y') return true;
      if (s == 'false' || s == '0' || s == 'no' || s == 'n') return false;
      return s.contains('exist') || s.contains('in');
    }
    if (data is Map) {
      for (final key in const [
        'exist',
        'exists',
        'is_exist',
        'isExist',
        'inBookcase',
        'in_bookcase',
        'bookcase',
        'status',
        'state',
        'is',
      ]) {
        if (data.containsKey(key)) {
          final v = data[key];
          if (v is bool) return v;
          if (v is num) return v != 0;
          if (v is String) return _parseCheckResult(v);
        }
      }
      return false;
    }
    return false;
  }

  static int _extractCaseId(dynamic data) {
    if (data is num) return max(0, data.toInt());
    if (data is String) {
      final n = int.tryParse(data.trim());
      return n != null && n > 0 ? n : 0;
    }
    if (data is Map) {
      for (final key in const ['caseid', 'caseId', 'case_id', 'id']) {
        final v = data[key];
        if (v != null) {
          final n = asInt(v);
          if (n > 0) return n;
        }
      }
      for (final key in const ['item', 'bookcase', 'data', 'info']) {
        final nested = data[key];
        if (nested is Map) {
          final n = _extractCaseId(nested);
          if (n > 0) return n;
        }
      }
      return 0;
    }
    if (data is List && data.isNotEmpty) return _extractCaseId(data.first);
    return 0;
  }

  Future<void> logout() async {
    try {
      await _post('client/bilinovel/user/logout');
    } catch (_) {
      // 本地仍然清除登录态
    }
  }

  static String _uuidV4NoDash() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }
}
