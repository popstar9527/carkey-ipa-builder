// 五菱官方账号登录通道
// 走与「五菱汽车 / LING Club」App 同一套 openapi.baojun.net 网关，
// 用手机号 + 短信验证码换取 sgmwaccesstoken / sgmwclientid / sgmwclientsecret。
// 接口路径官方未公开，默认给了候选值，登录页里可直接改。

import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

const String LOGIN_API_BASE = 'https://openapi.baojun.net/junApi/sgmw';
const String LOGIN_APP_CODE = 'sgmw_llb';
const String LOGIN_APP_VERSION = '1656';
const String LOGIN_SYSTEM = 'android';
const String LOGIN_SYSTEM_VERSION = '10';

const String DEFAULT_SEND_CODE_PATH = 'user/sms/sendVerifyCode';
const String DEFAULT_LOGIN_PATH = 'user/sms/login';

class LoginConfig {
  String base;
  String sendCodePath;
  String loginPath;

  LoginConfig({
    this.base = LOGIN_API_BASE,
    this.sendCodePath = DEFAULT_SEND_CODE_PATH,
    this.loginPath = DEFAULT_LOGIN_PATH,
    });

  static String _pick(Map<String, String>? src, String key, String fallback) {
    final v = src == null ? null : src[key];
    if (v == null || v.trim().isEmpty) return fallback;
    return v.trim();
  }

  factory LoginConfig.fromSettings(Map<String, String>? src) {
    return LoginConfig(
      base: _pick(src, 'loginBase', LOGIN_API_BASE),
      sendCodePath: _pick(src, 'sendCodePath', DEFAULT_SEND_CODE_PATH),
      loginPath: _pick(src, 'loginPath', DEFAULT_LOGIN_PATH),
    );
  }

  Map<String, String> toSettings() => {
        'loginBase': base,
        'sendCodePath': sendCodePath,
        'loginPath': loginPath,
      };
}

class LoginOutcome {
  final bool ok;
  final String message;
  final String? accessToken;
  final String? clientId;
  final String? clientSecret;

  LoginOutcome({
    required this.ok,
    required this.message,
    this.accessToken,
    this.clientId,
    this.clientSecret,
  });

  bool get hasCredentials =>
      (accessToken ?? '').isNotEmpty &&
      (clientId ?? '').isNotEmpty &&
      (clientSecret ?? '').isNotEmpty;
}

class WulingLogin {
  static String _randomLetters(int length) {
    const String letters =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
    final Random random = Random();
    return List.generate(length, (index) => letters[random.nextInt(letters.length)])
        .join();
  }

  static String _sign(String token, int timestamp, String nonce, String clientId,
      String clientSecret) {
    final String signStr = token +
        timestamp.toString() +
        nonce +
        clientId +
        clientSecret +
        LOGIN_APP_CODE +
        LOGIN_APP_VERSION +
        LOGIN_SYSTEM +
        LOGIN_SYSTEM_VERSION;
    return md5.convert(utf8.encode(signStr)).toString().toLowerCase();
  }

  static Future<Map<String, dynamic>> _post(
    String base,
    String path,
    Map<String, dynamic> data, {
    String token = '',
    String clientId = '',
    String clientSecret = '',
  }) async {
    final String nonce = _randomLetters(10);
    final int timestamp = DateTime.now().millisecondsSinceEpoch;
    final String signature = _sign(token, timestamp, nonce, clientId, clientSecret);
    final Uri uri = Uri.parse('$base/$path');

    final Map<String, String> headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json; charset=UTF-8',
      'User-Agent': 'okhttp/4.9.0',
      'channel': 'linglingbang',
      'platformNo': 'Android',
      'appVersionCode': '1677',
      'version': 'V8.2.10',
      'imei': 'a-c62b2f538bf34758',
      'imsi': 'unknown',
      'deviceModel': 'MI 8',
      'deviceBrand': 'Xiaomi',
      'deviceType': 'Android',
      'accessChannel': '1',
      'sgmwaccesstoken': token,
      'sgmwtimestamp': timestamp.toString(),
      'sgmwnonce': nonce,
      'sgmwclientid': clientId,
      'sgmwclientsecret': clientSecret,
      'sgmwappcode': LOGIN_APP_CODE,
      'sgmwappversion': LOGIN_APP_VERSION,
      'sgmwsystem': LOGIN_SYSTEM,
      'sgmwsystemversion': LOGIN_SYSTEM_VERSION,
      'sgmwsignature': signature,
    };

    try {
      final http.Response response =
          await http.post(uri, headers: headers, body: jsonEncode(data));
      if (response.body.isEmpty) {
        return {'_httpStatus': response.statusCode};
      }
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        decoded['_httpStatus'] = response.statusCode;
        return decoded;
      }
      return {'_httpStatus': response.statusCode, 'data': decoded};
    } catch (e) {
      return {'_error': e.toString()};
    }
  }

  static String _messageOf(Map<String, dynamic> res) {
    for (final key in ['msg', 'message', 'errMsg', 'errorMsg', 'desc']) {
      final v = res[key];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString();
    }
    final code = res['code'] ?? res['status'] ?? res['resultCode'];
    if (code != null) return '返回码 $code';
    if (res['_error'] != null) return '网络错误：${res['_error']}';
    if (res['_httpStatus'] != null) return 'HTTP ${res['_httpStatus']}';
    return '请检查接口路径';
  }

  static bool _isOk(Map<String, dynamic> res) {
    final status = res['_httpStatus'];
    if (status != null && status is int && status != 200) return false;
    if (res['_error'] != null) return false;
    final code = res['code'] ?? res['status'] ?? res['resultCode'] ?? res['errCode'];
    if (code == null) return true;
    final String text = code.toString();
    return text == '0' || text == '200' || text == '0000' || text.toLowerCase() == 'success';
  }

  static String? _deepFind(dynamic node, bool Function(String key) match) {
    if (node is Map) {
      for (final entry in node.entries) {
        final String key =
            entry.key.toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        if (match(key) && entry.value is String && (entry.value as String).isNotEmpty) {
          return entry.value as String;
        }
      }
      for (final entry in node.entries) {
        final found = _deepFind(entry.value, match);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _deepFind(item, match);
        if (found != null) return found;
      }
    }
    return null;
  }

  static bool _isTokenKey(String k) =>
      k == 'token' ? false : (k.endsWith('accesstoken') || k == 'sgmwtoken');

  static Future<LoginOutcome> sendCode(LoginConfig config, String phone) async {
    if (phone.trim().length < 11) {
      return LoginOutcome(ok: false, message: '请输入 11 位手机号');
    }
    final res = await _post(config.base, config.sendCodePath, {
      'phone': phone.trim(),
      'mobile': phone.trim(),
      'phoneNumber': phone.trim(),
    });
    if (!_isOk(res)) {
      return LoginOutcome(ok: false, message: '验证码发送失败：${_messageOf(res)}');
    }
    return LoginOutcome(ok: true, message: '验证码已发送，请查收短信');
  }

  static Future<LoginOutcome> verifyCode(
      LoginConfig config, String phone, String code) async {
    if (phone.trim().length < 11) {
      return LoginOutcome(ok: false, message: '请输入 11 位手机号');
    }
    if (code.trim().length < 4) {
      return LoginOutcome(ok: false, message: '请输入收到的验证码');
    }
    final res = await _post(config.base, config.loginPath, {
      'phone': phone.trim(),
      'mobile': phone.trim(),
      'phoneNumber': phone.trim(),
      'smsCode': code.trim(),
      'code': code.trim(),
      'verifyCode': code.trim(),
    });
    if (!_isOk(res)) {
      return LoginOutcome(ok: false, message: '登录失败：${_messageOf(res)}');
    }

    final String? token = _deepFind(res, _isTokenKey);
    final String? clientId = _deepFind(res, (k) => k.endsWith('clientid'));
    final String? clientSecret = _deepFind(res, (k) => k.endsWith('clientsecret'));

    final outcome = LoginOutcome(
      ok: true,
      message: '登录成功',
      accessToken: token,
      clientId: clientId,
      clientSecret: clientSecret,
    );

    if (!outcome.hasCredentials) {
      return LoginOutcome(
          ok: false,
          message: '接口返回成功，但没找到 token（accessToken/clientId/clientSecret），请核对登录接口路径');
    }
    return outcome;
  }
}
