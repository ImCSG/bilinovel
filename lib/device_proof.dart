import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/api.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/curves/prime256v1.dart';
import 'package:pointycastle/macs/hmac.dart';
import 'package:pointycastle/signers/ecdsa_signer.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 官方 2.0.0 客户端新增的设备证明（X-BN-* 请求头）。
///
/// 每台设备生成一对 P-256 密钥并持久化，登录后服务端会把令牌与设备公钥绑定。
/// 签名串共 11 行，以换行连接：
/// BN-DEVICE-1 / method / appPath / hash(query) / hash(contentType) /
/// bodyDigest / hash(token) / hash(spkiDer) / versionCode / time / nonce
class DeviceProofKey {
  final BigInt d;
  final Uint8List publicPoint; // 04 || X || Y（未压缩点，65 字节）
  final Uint8List spkiDer;

  DeviceProofKey._(this.d, this.publicPoint, this.spkiDer);

  static const String _prefsPrivate = 'bn_device_priv';
  static const String _prefsPublic = 'bn_device_pub';

  /// P-256 SubjectPublicKeyInfo 的固定前缀。
  static final Uint8List _spkiPrefix = Uint8List.fromList(const [
    0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02,
    0x01, 0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07, 0x03,
    0x42, 0x00,
  ]);

  static ECCurve_prime256v1 get _curve => ECCurve_prime256v1();

  static Future<DeviceProofKey> load() async {
    final prefs = await SharedPreferences.getInstance();
    final privHex = prefs.getString(_prefsPrivate);
    final pubHex = prefs.getString(_prefsPublic);
    if (privHex != null && pubHex != null) {
      try {
        final d = BigInt.parse(privHex, radix: 16);
        final publicPoint = _hexToBytes(pubHex);
        if (publicPoint.length == 65) {
          return DeviceProofKey._(d, publicPoint, _buildSpki(publicPoint));
        }
      } catch (_) {
        // 损坏的密钥直接重新生成
      }
    }
    final key = _generate();
    await prefs.setString(_prefsPrivate, _bigIntToHex(key.d, 64));
    await prefs.setString(_prefsPublic, _bytesToHex(key.publicPoint));
    return key;
  }

  static DeviceProofKey _generate() {
    final curve = _curve;
    final n = curve.n;
    final rnd = Random.secure();
    BigInt d;
    do {
      final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
      d = BigInt.parse(bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
          radix: 16);
    } while (d == BigInt.zero || d >= n);
    final q = curve.G * d;
    final point = Uint8List.fromList(q!.getEncoded(false));
    return DeviceProofKey._(d, point, _buildSpki(point));
  }

  static Uint8List _buildSpki(Uint8List publicPoint) {
    final out = BytesBuilder(copy: false);
    out.add(_spkiPrefix);
    out.add(publicPoint);
    return out.toBytes();
  }

  /// 对规范化签名串做 SHA256withECDSA（DER 编码），返回 base64url（无填充）。
  String signBase64Url(String message) {
    // 使用 RFC6979 确定性 k：不依赖 pointycastle 的 SecureRandom 注册表，
    // 避免默认随机数工厂未注册时签名抛异常（此前导致设备签名头缺失）。
    final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64));
    final priv = ECPrivateKey(d, _curve);
    signer.init(true, PrivateKeyParameter<ECPrivateKey>(priv));
    final sig = signer.generateSignature(
      Uint8List.fromList(utf8.encode(message)),
    ) as ECSignature;
    final der = _encodeDerSignature(sig.r, sig.s);
    return base64Url.encode(der).replaceAll('=', '');
  }

  /// 公钥 SPKI DER 的 base64url（无填充），即 X-BN-Device-Key。
  String get publicKeyHeader =>
      base64Url.encode(spkiDer).replaceAll('=', '');

  /// SPKI DER 的 SHA-256 十六进制摘要。
  String get spkiHash => crypto.sha256.convert(spkiDer).toString();

  static Uint8List _encodeDerSignature(BigInt r, BigInt s) {
    List<int> encInt(BigInt v) {
      var h = v.toRadixString(16);
      if (h.length.isOdd) h = '0$h';
      var bytes = _hexToBytes(h);
      if (bytes.isNotEmpty && (bytes[0] & 0x80) != 0) {
        bytes = Uint8List.fromList([0, ...bytes]);
      }
      return [0x02, bytes.length, ...bytes];
    }

    final body = <int>[...encInt(r), ...encInt(s)];
    return Uint8List.fromList([0x30, body.length, ...body]);
  }
}

/// 设备证明签名工具；每次请求的签名串见 [canonicalString]。
class DeviceProof {
  final DeviceProofKey key;

  DeviceProof(this.key);

  static String hashHexOfString(String value) => _hashHex(value);

  static String _hashHex(String value) =>
      crypto.sha256.convert(utf8.encode(value)).toString();

  static String _hashHexBytes(List<int> bytes) =>
      crypto.sha256.convert(bytes).toString();

  /// bodyDigest：JSON / 空体为 hash(字节)；multipart 为
  /// hash(各 part 的 [hash(Content-Disposition), hash(Content-Type), hash(body)] 拼接)。
  static String bodyDigestForBytes(List<int> bytes) => _hashHexBytes(bytes);

  static String bodyDigestForMultipart(List<MultipartPartDigest> parts) {
    final sb = StringBuffer();
    for (final part in parts) {
      sb.write(_hashHex(part.contentDisposition));
      sb.write(_hashHex(part.contentType));
      sb.write(_hashHexBytes(part.body));
    }
    return _hashHex(sb.toString());
  }

  /// 生成 11 行规范化签名串。
  static String canonicalString({
    required String method,
    required String appPath,
    required String query,
    required String contentType,
    required String bodyDigest,
    required String token,
    required DeviceProofKey key,
    required String versionCode,
    required String time,
    required String nonce,
  }) {
    return [
      'BN-DEVICE-1',
      method.toUpperCase(),
      appPath,
      _hashHex(query),
      _hashHex(contentType),
      bodyDigest,
      _hashHex(token),
      key.spkiHash,
      versionCode,
      time,
      nonce,
    ].join('\n');
  }

  Map<String, String> headers({
    required String method,
    required String appPath,
    required String query,
    required String contentType,
    required String bodyDigest,
    required String token,
    required String versionCode,
    DateTime? now,
  }) {
    final seconds = ((now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000)
        .toString();
    final nonce = _uuidV4NoDash();
    final canonical = canonicalString(
      method: method,
      appPath: appPath,
      query: query,
      contentType: contentType,
      bodyDigest: bodyDigest,
      token: token,
      key: key,
      versionCode: versionCode,
      time: seconds,
      nonce: nonce,
    );
    return {
      'X-BN-Device-Key': key.publicKeyHeader,
      'X-BN-Nonce': nonce,
      'X-BN-Time': seconds,
      'X-BN-Signature': key.signBase64Url(canonical),
    };
  }
}

class MultipartPartDigest {
  final String contentDisposition;
  final String contentType;
  final List<int> body;

  const MultipartPartDigest({
    required this.contentDisposition,
    required this.contentType,
    required this.body,
  });
}

String _bytesToHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Uint8List _hexToBytes(String hex) {
  final h = hex.length.isOdd ? '0$hex' : hex;
  final out = Uint8List(h.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(h.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String _bigIntToHex(BigInt value, [int? width]) {
  var h = value.toRadixString(16);
  if (h.length.isOdd) h = '0$h';
  if (width != null && h.length < width) {
    h = h.padLeft(width, '0');
  }
  return h;
}

String _uuidV4NoDash() {
  final rnd = Random.secure();
  final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
