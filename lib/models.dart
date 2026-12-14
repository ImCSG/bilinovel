import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

int asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

String asStr(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  return v.toString();
}

class Novel {
  final int id;
  final String title;
  final String author;
  final String cover;
  final String intro;
  final List<String> tags;
  final bool finished;
  final int words;
  final String lastUpdate;
  final String lastVolume;
  final String lastChapter;
  final double rating;
  final int ratingCount;

  Novel({
    required this.id,
    required this.title,
    required this.author,
    required this.cover,
    required this.intro,
    required this.tags,
    required this.finished,
    required this.words,
    required this.lastUpdate,
    required this.lastVolume,
    required this.lastChapter,
    required this.rating,
    required this.ratingCount,
  });

  factory Novel.fromJson(Map<String, dynamic> json) {
    final keywords = asStr(json['keywords']).trim();
    final rateNum = asInt(json['ratenum']);
    final rateSum = asInt(json['ratesum']);
    final lastUpdate = asStr(json['lastupdates']).isNotEmpty
        ? asStr(json['lastupdates'])
        : _dateFromTimestamp(asInt(json['lastupdate']));
    return Novel(
      id: asInt(json['articleid']),
      title: asStr(json['articlename'], '未命名').trim(),
      author: asStr(json['author'], '佚名').trim(),
      cover: asStr(json['cover']).trim(),
      intro: asStr(json['intro']).replaceAll('\r\n', '\n').trim(),
      tags: keywords
          .split(RegExp(r'[\s,，、]+'))
          .where((e) => e.isNotEmpty)
          .toList(),
      finished: asInt(json['fullflag']) == 1,
      words: asInt(json['words']),
      lastUpdate: lastUpdate,
      lastVolume: asStr(json['lastvolume']).trim(),
      lastChapter: asStr(json['lastchapter']).trim(),
      rating: rateNum > 0 ? rateSum / 10.0 / rateNum : 0,
      ratingCount: rateNum,
    );
  }

  String get statusText => finished ? '已完结' : '连载中';

  String get wordsText {
    if (words <= 0) return '';
    if (words >= 10000) {
      return '${(words / 10000).toStringAsFixed(1)} 万字';
    }
    return '$words 字';
  }

  static String _dateFromTimestamp(int ts) {
    if (ts <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  Map<String, dynamic> toShelfJson() => {
        'articleid': id,
        'articlename': title,
        'author': author,
        'cover': cover,
        'intro': intro,
        'fullflag': finished ? 1 : 0,
        'keywords': tags.join(' '),
        'words': words,
        'lastupdates': lastUpdate,
        'lastvolume': lastVolume,
        'lastchapter': lastChapter,
      };
}

/// 宽松解析接口返回的时间：可能是秒/毫秒时间戳（数字或字符串），
/// 也可能是 "yyyy-MM-dd HH:mm:ss" 之类的日期字符串。解析失败返回 null。
DateTime? parseApiTime(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is num) {
    final n = v.toInt();
    if (n <= 0) return null;
    final ms = n > 100000000000 ? n : n * 1000;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }
  if (v is String) {
    final s = v.trim();
    if (s.isEmpty) return null;
    final n = int.tryParse(s);
    if (n != null) {
      if (n <= 0) return null;
      final ms = n > 100000000000 ? n : n * 1000;
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    final normalized = s.contains('T') ? s : s.replaceFirst(' ', 'T');
    return DateTime.tryParse(normalized);
  }
  return null;
}

/// 云书架条目（POST client/bilinovel/bookcase/list 返回的数组元素）。
/// 字段可能为 string 或 int，统一做宽松解析；解析失败不抛异常。
class BookshelfItem {
  final int caseId;
  final int articleId;
  final String articleName;
  final String author;
  final String poster;
  final int classId;
  final int chapterId;
  final String chapterName;
  final int chapterOrder;
  final int pageId;
  final int progress;
  final DateTime? joinDate;
  final DateTime? lastUpdate;
  final DateTime? lastVisit;
  final String lastChapter;
  final int lastChapterId;
  final int words;
  final int allVote;
  final int goodNum;
  final String intro;

  BookshelfItem({
    required this.caseId,
    required this.articleId,
    required this.articleName,
    required this.author,
    required this.poster,
    required this.classId,
    required this.chapterId,
    required this.chapterName,
    required this.chapterOrder,
    required this.pageId,
    required this.progress,
    required this.joinDate,
    required this.lastUpdate,
    required this.lastVisit,
    required this.lastChapter,
    required this.lastChapterId,
    required this.words,
    required this.allVote,
    required this.goodNum,
    required this.intro,
  });

  factory BookshelfItem.fromJson(Map<String, dynamic> json) {
    final rawProgress = asInt(json['progress']);
    final rawOrder = asInt(json['chapterorder']);
    final rawChapterId = asInt(json['chapterid']);
    final rawLastChapterId = asInt(json['lastchapterid']);
    final chapterName = asStr(json['chaptername']).trim();
    final lastChapter = asStr(json['lastchapter']).trim();
    return BookshelfItem(
      caseId: asInt(json['caseid']),
      articleId: asInt(json['articleid']),
      articleName: asStr(json['articlename']).trim(),
      author: asStr(json['author']).trim(),
      poster: asStr(json['poster']).trim(),
      classId: asInt(json['classid']),
      chapterId: rawChapterId,
      chapterName: chapterName.isNotEmpty ? chapterName : lastChapter,
      chapterOrder: rawOrder,
      pageId: asInt(json['pageid']),
      progress: rawProgress.clamp(0, 100).toInt(),
      joinDate: parseApiTime(json['joindate']),
      lastUpdate: parseApiTime(json['lastupdate']),
      lastVisit: parseApiTime(json['lastvisit']),
      lastChapter: lastChapter.isNotEmpty ? lastChapter : chapterName,
      lastChapterId: rawLastChapterId,
      words: asInt(json['words']),
      allVote: asInt(json['allvote']),
      goodNum: asInt(json['goodnum']),
      intro: asStr(json['intro']).replaceAll('\r\n', '\n').trim(),
    );
  }

  /// 最近一次活动时间（用于与本地进度比较新鲜度）。
  DateTime? get updatedAt {
    DateTime? best;
    for (final t in [lastUpdate, lastVisit, joinDate]) {
      if (t != null && (best == null || t.isAfter(best))) best = t;
    }
    return best;
  }

  /// 远端记录里是否带有可用的阅读进度。
  bool get hasProgress =>
      chapterId > 0 ||
      lastChapterId > 0 ||
      chapterName.isNotEmpty ||
      lastChapter.isNotEmpty;

  /// 转换成 App 内统一的 Novel，封面按现有图片相对路径规则补全。
  Novel toNovel() {
    final cover = poster.isEmpty ? '' : resolveImageUrl(poster);
    final dt = lastUpdate ?? updatedAt;
    String date = '';
    if (dt != null) {
      String two(int n) => n.toString().padLeft(2, '0');
      date = '${dt.year}-${two(dt.month)}-${two(dt.day)}';
    }
    final title = articleName.isNotEmpty ? articleName : '未命名';
    final authorText = author.isNotEmpty ? author : '佚名';
    return Novel(
      id: articleId,
      title: title,
      author: authorText,
      cover: cover,
      intro: intro,
      tags: const [],
      finished: false,
      words: words,
      lastUpdate: date,
      lastVolume: '',
      lastChapter: lastChapter,
      rating: 0,
      ratingCount: 0,
    );
  }
}

class Chapter {
  final int id;
  final String title;
  final int words;

  Chapter({required this.id, required this.title, required this.words});

  factory Chapter.fromJson(Map<String, dynamic> json) => Chapter(
        id: asInt(json['chapterid']),
        title: asStr(json['chaptername'], '未命名章节').trim(),
        words: asInt(json['words']),
      );
}

class Volume {
  final int id;
  final String title;
  final List<Chapter> chapters;

  Volume({required this.id, required this.title, required this.chapters});
}

class BookCatalog {
  final List<Volume> volumes;
  final List<Chapter> flat;

  BookCatalog(this.volumes, this.flat);

  int indexOfChapter(int chapterId) =>
      flat.indexWhere((c) => c.id == chapterId);
}

/// 章节正文块：段落或插图。
class ContentBlock {
  final String? text;
  final String? image;

  const ContentBlock.text(this.text) : image = null;
  const ContentBlock.image(this.image) : text = null;

  bool get isImage => image != null;

  Map<String, dynamic> toJson() =>
      image != null ? {'i': image} : {'t': text};

  factory ContentBlock.fromJson(Map<String, dynamic> json) =>
      json['i'] != null ? ContentBlock.image(asStr(json['i'])) : ContentBlock.text(asStr(json['t']));
}

class ChapterContent {
  final int chapterId;
  final String chapterName;
  final bool isImage;
  final List<ContentBlock> blocks;
  final int wordCount;

  ChapterContent({
    required this.chapterId,
    required this.chapterName,
    required this.isImage,
    required this.blocks,
    required this.wordCount,
  });

  factory ChapterContent.fromJson(Map<String, dynamic> json) {
    final isImage = json['isImage'] == true;
    final rawText = asStr(json['text']);
    final images = (json['images'] as List? ?? [])
        .map((e) => asStr((e as Map)['path']).trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final blocks = <ContentBlock>[];
    if (isImage) {
      // 插图章：先保留章节文字（如“封面 插画”），再依次展示所有图片
      for (final line in rawText.split(RegExp(r'\r?\n'))) {
        final t = line.trim();
        if (t.isNotEmpty) blocks.add(ContentBlock.text(t));
      }
      for (final img in images) {
        blocks.add(ContentBlock.image(img));
      }
    } else if (rawText.contains('<')) {
      blocks.addAll(parseChapterHtml(rawText));
    } else {
      for (final line in rawText.split(RegExp(r'\r?\n'))) {
        final t = line.trim();
        if (t.isNotEmpty) blocks.add(ContentBlock.text(t));
      }
      // 正文中夹带的插图
      for (final img in images) {
        blocks.add(ContentBlock.image(img));
      }
    }
    final wc = blocks
        .where((b) => !b.isImage)
        .fold<int>(0, (sum, b) => sum + (b.text?.length ?? 0));
    return ChapterContent(
      chapterId: asInt(json['chapterid']),
      chapterName: asStr(json['chaptername'], '正文').trim(),
      isImage: isImage,
      blocks: blocks,
      wordCount: wc,
    );
  }

  Map<String, dynamic> toJson() => {
        'chapterid': chapterId,
        'chaptername': chapterName,
        'isImage': isImage,
        'blocks': blocks.map((b) => b.toJson()).toList(),
        'wordCount': wordCount,
      };
}

/// 解析哔哩轻小说接口返回的章节 HTML（contentFormat=2）：保留段落与插图。
List<ContentBlock> parseChapterHtml(String source) {
  final document = html_parser.parse(source);
  final blocks = <ContentBlock>[];
  final buffer = StringBuffer();

  void flush() {
    final text = buffer
        .toString()
        .replaceAll('\u00a0', ' ')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .trim();
    if (text.isNotEmpty) blocks.add(ContentBlock.text(text));
    buffer.clear();
  }

  void visit(dom.Node node) {
    if (node.nodeType == dom.Node.TEXT_NODE) {
      buffer.write(node.text ?? '');
      return;
    }
    if (node.nodeType != dom.Node.ELEMENT_NODE) return;
    final el = node as dom.Element;
    final tag = el.localName;
    if (tag == 'script' || tag == 'style') return;
    if (tag == 'img') {
      final src = (el.attributes['src'] ?? '').trim();
      if (src.isNotEmpty) {
        flush();
        blocks.add(ContentBlock.image(src));
      }
      return;
    }
    if (tag == 'br') {
      flush();
      return;
    }
    final isBlock = const {
      'p',
      'div',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'li',
      'blockquote',
      'section',
      'article',
    }.contains(tag);
    if (isBlock) {
      flush();
      for (final child in el.nodes) {
        visit(child);
      }
      flush();
    } else {
      for (final child in el.nodes) {
        visit(child);
      }
    }
  }

  for (final node in document.body?.nodes ?? const <dom.Node>[]) {
    visit(node);
  }
  flush();
  return blocks;
}

/// 统一相对路径为可访问的图片 URL。
String resolveImageUrl(String raw) {
  var src = raw.trim();
  if (src.isEmpty) return src;
  if (src.startsWith('//')) return 'https:$src';
  if (src.startsWith('http://') || src.startsWith('https://')) return src;
  if (src.startsWith('/')) return 'https://www.bilinovel.net$src';
  return 'https://www.bilinovel.net/files/article/image/$src';
}
