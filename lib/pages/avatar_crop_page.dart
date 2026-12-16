import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../theme.dart';

/// 头像裁剪：1:1 正方形取景，拖动/双指缩放，输出 120×120 JPEG。
/// 输出尺寸与官方客户端一致（MAX_AVATAR_RESULT_PX = 120）。
class AvatarCropPage extends StatefulWidget {
  const AvatarCropPage({
    super.key,
    required this.previewBytes,
    required this.source,
  });

  /// 已按 EXIF 方向转正的预览图（JPEG/PNG 字节）。
  final Uint8List previewBytes;

  /// 已转正的原始解码图，用于最终裁切。
  final img.Image source;

  @override
  State<AvatarCropPage> createState() => _AvatarCropPageState();
}

class _AvatarCropPageState extends State<AvatarCropPage> {
  static const double _minScale = 1.0;
  static const double _maxScale = 4.0;

  double _scale = 1.0;
  Offset _offset = Offset.zero;

  double _baseScale = 1.0;
  Offset _baseOffset = Offset.zero;
  Offset _startFocal = Offset.zero;
  double _side = 0.0;

  bool _busy = false;

  double get _imageAspect {
    final w = widget.source.width;
    final h = widget.source.height;
    if (w <= 0 || h <= 0) return 1.0;
    return w / h;
  }

  /// 让图片刚好盖满取景框的缩放比例（scale = 1 时的实际倍数）。
  double get _coverScale => _imageAspect >= 1.0 ? 1.0 : 1.0 / _imageAspect;

  void _clampOffset() {
    final visible = _side;
    if (visible <= 0) return;
    final w = widget.source.width * _coverScale * _scale;
    final h = widget.source.height * _coverScale * _scale;
    final maxX = math.max(0.0, (w - visible) / 2);
    final maxY = math.max(0.0, (h - visible) / 2);
    _offset = Offset(
      _offset.dx.clamp(-maxX, maxX).toDouble(),
      _offset.dy.clamp(-maxY, maxY).toDouble(),
    );
  }

  void _onScaleStart(ScaleStartDetails details) {
    _baseScale = _scale;
    _baseOffset = _offset;
    _startFocal = details.focalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final nextScale = (_baseScale * details.scale).clamp(_minScale, _maxScale).toDouble();
    setState(() {
      _scale = nextScale;
      _offset = _baseOffset + (details.focalPoint - _startFocal);
      _clampOffset();
    });
  }

  void _reset() {
    setState(() {
      _scale = 1.0;
      _offset = Offset.zero;
    });
  }

  Future<void> _done() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final src = widget.source;
      final iw = src.width;
      final ih = src.height;
      final side = _side > 0 ? _side : math.min(iw.toDouble(), ih.toDouble());
      final factor = _coverScale * _scale;
      if (factor <= 0) return;

      // 取景框在原始图上的边长（不超过短边）。
      final srcSide = math.min(side / factor, math.min(iw, ih).toDouble());
      // 取景框中心在原始图上的坐标。
      final cx = iw / 2.0 - _offset.dx / factor;
      final cy = ih / 2.0 - _offset.dy / factor;
      final x0 = (cx - srcSide / 2).clamp(0.0, iw - srcSide).toDouble();
      final y0 = (cy - srcSide / 2).clamp(0.0, ih - srcSide).toDouble();

      final cropSize = srcSide.round().clamp(1, math.min(iw, ih)).toInt();
      final x = x0.round();
      final y = y0.round();
      final crop = img.copyCrop(
        src,
        x: x,
        y: y,
        width: math.min(cropSize, iw - x),
        height: math.min(cropSize, ih - y),
      );
      final result = img.copyResize(
        crop,
        width: 120,
        height: 120,
        interpolation: img.Interpolation.linear,
      );
      final bytes = Uint8List.fromList(img.encodeJpg(result, quality: 88));
      if (!mounted) return;
      Navigator.of(context).pop<Uint8List>(bytes);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('裁剪失败，请换一张图片试试'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPaper,
      body: PaperBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(),
              Expanded(
                child: Center(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final side = math.min(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      _side = side;
                      _clampOffset();
                      return SizedBox(
                        width: side,
                        height: side,
                        child: GestureDetector(
                          onScaleStart: _onScaleStart,
                          onScaleUpdate: _onScaleUpdate,
                          child: ClipRect(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()
                                    ..translate(_offset.dx, _offset.dy)
                                    ..scale(_scale),
                                  child: Image.memory(
                                    widget.previewBytes,
                                    fit: BoxFit.cover,
                                    width: side,
                                    height: side,
                                    filterQuality: FilterQuality.high,
                                    gaplessPlayback: true,
                                  ),
                                ),
                                const Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: _CircleMaskPainter(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 6, 2),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            color: kInk,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              '裁剪头像',
              style: serif(size: 17, weight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : _done,
            style: TextButton.styleFrom(
              foregroundColor: kAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(kRadiusSmall),
              ),
            ),
            child: Text(
              _busy ? '处理中…' : '完成',
              style: sans(
                size: 14,
                weight: FontWeight.w600,
                color: _busy ? kInkFaint : kAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '双指缩放、拖动调整位置，保存为 120 × 120 方形头像。',
              style: sans(size: 12, color: kInkSoft, height: 1.6),
            ),
          ),
          TextButton(
            onPressed: _reset,
            style: TextButton.styleFrom(
              foregroundColor: kInkSoft,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(kRadiusSmall),
              ),
            ),
            child: Text(
              '还原',
              style: sans(
                size: 13,
                weight: FontWeight.w500,
                color: kInkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleMaskPainter extends CustomPainter {
  const _CircleMaskPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final path = Path()
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: center, radius: radius - 1))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, Paint()..color = const Color(0x8C1F1D18));
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white70,
    );
  }

  @override
  bool shouldRepaint(covariant _CircleMaskPainter oldDelegate) => false;
}
