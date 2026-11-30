import 'dart:async';

import 'package:flutter/material.dart';

import '../api/wuling_login.dart';
import '../model/Global.dart';

class LoginPage extends StatefulWidget {
  @override
  _LoginPageState createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();
  final _baseController = TextEditingController(text: LOGIN_API_BASE);
  final _sendPathController = TextEditingController(text: DEFAULT_SEND_CODE_PATH);
  final _loginPathController = TextEditingController(text: DEFAULT_LOGIN_PATH);

  bool _sending = false;
  bool _loggingIn = false;
  String _status = '';
  Color _statusColor = Colors.white70;
  Timer? _ticker;
  int _countdown = 0;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _phoneController.dispose();
    _codeController.dispose();
    _baseController.dispose();
    _sendPathController.dispose();
    _loginPathController.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final settings = await Global.loadApiSettings();
    if (settings == null) return;
    final config = LoginConfig.fromSettings(settings);
    if (!mounted) return;
    setState(() {
      _baseController.text = config.base;
      _sendPathController.text = config.sendCodePath;
      _loginPathController.text = config.loginPath;
      final phone = settings['loginPhone'];
      if (phone != null && phone.isNotEmpty) _phoneController.text = phone;
    });
  }

  LoginConfig get _config => LoginConfig(
        base: _baseController.text.trim().isEmpty
            ? LOGIN_API_BASE
            : _baseController.text.trim(),
        sendCodePath: _sendPathController.text.trim().isEmpty
            ? DEFAULT_SEND_CODE_PATH
            : _sendPathController.text.trim(),
        loginPath: _loginPathController.text.trim().isEmpty
            ? DEFAULT_LOGIN_PATH
            : _loginPathController.text.trim(),
      );

  void _setStatus(String text, Color color) {
    if (!mounted) return;
    setState(() {
      _status = text;
      _statusColor = color;
    });
  }

  void _startCountdown() {
    _ticker?.cancel();
    setState(() => _countdown = 60);
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _countdown = _countdown > 0 ? _countdown - 1 : 0;
      });
      if (_countdown == 0) timer.cancel();
    });
  }

  Future<void> _sendCode() async {
    if (_sending) return;
    setState(() => _sending = true);
    _setStatus('正在发送验证码...', Colors.white70);
    final outcome = await WulingLogin.sendCode(_config, _phoneController.text);
    if (!mounted) return;
    setState(() => _sending = false);
    _setStatus(outcome.message, outcome.ok ? Colors.greenAccent : Colors.redAccent);
    if (outcome.ok) _startCountdown();
  }

  Future<void> _login() async {
    if (_loggingIn) return;
    setState(() => _loggingIn = true);
    _setStatus('正在登录官方账号...', Colors.white70);
    final outcome =
        await WulingLogin.verifyCode(_config, _phoneController.text, _codeController.text);
    if (!mounted) return;

    if (!outcome.ok || !outcome.hasCredentials) {
      setState(() => _loggingIn = false);
      _setStatus(outcome.message, Colors.redAccent);
      return;
    }

    try {
      final existing = await Global.loadApiSettings() ?? <String, String>{};
      final merged = Map<String, String>.from(existing);
      merged['accessToken'] = outcome.accessToken!;
      merged['clientId'] = outcome.clientId!;
      merged['clientSecret'] = outcome.clientSecret!;
      merged['loginPhone'] = _phoneController.text.trim();
      merged.addAll(_config.toSettings());
      await Global.saveApiSettings(merged);
      Global.updateApiSettings(
          outcome.clientId!, outcome.accessToken!, outcome.clientSecret!);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loggingIn = false);
      _setStatus('登录成功但保存失败：$e', Colors.orangeAccent);
      return;
    }

    _setStatus('登录成功，正在读取车辆…', Colors.greenAccent);
    try {
      await Global.initializeApi();
      Global.wulingApi.getCarStatus();
    } catch (e) {
      // 读取失败不影响进入首页，首页可手动刷新
    }
    if (!mounted) return;
    setState(() => _loggingIn = false);
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/HomePage');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('五菱官方账号登录',
            style: TextStyle(color: Colors.white, fontSize: 18)),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('用你的「五菱汽车 / LING Club」账号登录，登录后自动换取车控凭据，无需再折腾抓包。',
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4)),
            const SizedBox(height: 18),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: '手机号',
                labelStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Icon(Icons.phone_iphone, color: Colors.white54),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white24),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.lightBlueAccent),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _codeController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: '短信验证码',
                      labelStyle: const TextStyle(color: Colors.white54),
                      prefixIcon: const Icon(Icons.lock_outline, color: Colors.white54),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.white24),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.lightBlueAccent),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: (_sending || _countdown > 0) ? null : _sendCode,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueGrey,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(_countdown > 0 ? '${_countdown}s' : '获取验证码',
                        style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _loggingIn ? null : _login,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.lightBlue,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(_loggingIn ? '登录中…' : '登录并使用',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
              ),
            ),
            if (_status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_status,
                    style: TextStyle(color: _statusColor, fontSize: 13)),
              ),
            const SizedBox(height: 6),
            ExpansionTile(
              title: const Text('登录接口设置（首次可能需要改）',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
              iconColor: Colors.white54,
              collapsedTextColor: Colors.white70,
              childrenPadding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
              children: [
                _miniField(_baseController, '网关地址'),
                _miniField(_sendPathController, '发送验证码 path'),
                _miniField(_loginPathController, '登录 path'),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                      '这些路径来自官方 App 的登录请求，官方没有公开文档，若默认值返回异常，把抓到的 path 填进来即可。',
                      style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.4)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pushNamed(context, '/TokenSettings'),
                child: const Text('改用抓包请求头 / 手工填写 Token',
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniField(TextEditingController controller, String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextField(
        controller: controller,
        style: const TextStyle(color: Colors.white, fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
          isDense: true,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Colors.white24),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Colors.lightBlueAccent),
          ),
        ),
      ),
    );
  }
}
