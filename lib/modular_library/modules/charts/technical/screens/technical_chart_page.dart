import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

class TechnicalChartPage extends StatefulWidget {
  const TechnicalChartPage({super.key});

  @override
  State<TechnicalChartPage> createState() => _TechnicalChartPageState();
}

class _TechnicalChartPageState extends State<TechnicalChartPage>
    with WidgetsBindingObserver {
  static const _lastUrlKey = 'technical_chart.last_url';
  static const _scrollXKey = 'technical_chart.scroll_x';
  static const _scrollYKey = 'technical_chart.scroll_y';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  late final WebViewController _webViewController;
  bool _controllerReady = false;
  bool _isLoading = false;
  bool _restoreInitialScroll = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeWebView();
  }

  Future<void> _initializeWebView() async {
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF10151D))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _persistUrl(url);
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (url) async {
            await _persistUrl(url);
            if (mounted) setState(() => _isLoading = false);
            if (_restoreInitialScroll) {
              _restoreInitialScroll = false;
              await _restoreScrollPosition();
            }
            await _autofillSavedCredentials(url);
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url != null) _persistUrl(url);
          },
        ),
      );

    if (mounted) setState(() => _controllerReady = true);

    final preferences = await SharedPreferences.getInstance();
    final savedUrl = preferences.getString(_lastUrlKey);
    if (savedUrl != null && _isHttpUrl(savedUrl)) {
      _restoreInitialScroll = true;
      await _webViewController.loadRequest(Uri.parse(savedUrl));
    }
  }

  bool _isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  Future<void> _persistUrl(String value) async {
    if (!_isHttpUrl(value)) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_lastUrlKey, value);
  }

  Future<void> _savePageState() async {
    if (!_controllerReady) return;
    try {
      final currentUrl = await _webViewController.currentUrl();
      if (currentUrl != null) await _persistUrl(currentUrl);
      final position = await _webViewController.getScrollPosition();
      final preferences = await SharedPreferences.getInstance();
      await preferences.setDouble(_scrollXKey, position.dx);
      await preferences.setDouble(_scrollYKey, position.dy);
    } catch (_) {
      // The WebView may already be shutting down; the last saved URL remains valid.
    }
  }

  Future<void> _restoreScrollPosition() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final x = preferences.getDouble(_scrollXKey) ?? 0;
      final y = preferences.getDouble(_scrollYKey) ?? 0;
      if (x != 0 || y != 0) {
        await _webViewController.runJavaScript(
          'window.scrollTo(' + x.toStringAsFixed(1) + ', ' +
              y.toStringAsFixed(1) + ');',
        );
      }
    } catch (_) {
      // Some pages prevent programmatic scrolling.
    }
  }

  String _credentialPrefix(Uri uri) {
    final encodedOrigin =
        base64Url.encode(utf8.encode(uri.origin)).replaceAll('=', '');
    return 'technical_chart.credentials.$encodedOrigin';
  }

  Future<void> _autofillSavedCredentials(String pageUrl) async {
    final uri = Uri.tryParse(pageUrl);
    if (uri == null || uri.host.isEmpty) return;

    final prefix = _credentialPrefix(uri);
    final username = await _secureStorage.read(key: '$prefix.username');
    final password = await _secureStorage.read(key: '$prefix.password');
    if ((username == null || username.isEmpty) &&
        (password == null || password.isEmpty)) {
      return;
    }

    final usernameJson = jsonEncode(username ?? '');
    final passwordJson = jsonEncode(password ?? '');
    final script = '''
(function () {
  const savedUsername = $usernameJson;
  const savedPassword = $passwordJson;
  let attempts = 0;
  function visible(element) {
    return element && !element.disabled && element.getClientRects().length > 0;
  }
  function setNativeValue(element, value) {
    const setter = Object.getOwnPropertyDescriptor(
      window.HTMLInputElement.prototype, 'value'
    ).set;
    setter.call(element, value);
    element.dispatchEvent(new Event('input', { bubbles: true }));
    element.dispatchEvent(new Event('change', { bubbles: true }));
  }
  function fillLoginForm() {
    const passwordField = Array.from(
      document.querySelectorAll('input[type="password"]')
    ).find(visible);
    if (!passwordField) return false;
    const selectors = [
      'input[autocomplete="username"]',
      'input[autocomplete="email"]',
      'input[type="email"]',
      'input[name*="user" i]',
      'input[id*="user" i]',
      'input[name*="email" i]',
      'input[id*="email" i]',
      'input[name*="login" i]',
      'input[type="text"]'
    ];
    let usernameField = null;
    for (const selector of selectors) {
      usernameField = Array.from(
        document.querySelectorAll(selector)
      ).find(element => visible(element) && element !== passwordField);
      if (usernameField) break;
    }
    if (usernameField && savedUsername) {
      setNativeValue(usernameField, savedUsername);
    }
    if (savedPassword) setNativeValue(passwordField, savedPassword);
    return true;
  }
  const timer = setInterval(function () {
    attempts += 1;
    if (fillLoginForm() || attempts >= 20) clearInterval(timer);
  }, 700);
})();
''';
    try {
      await _webViewController.runJavaScript(script);
    } catch (_) {
      // A page may block script execution; credentials remain safely stored.
    }
  }

  Future<void> _openSiteSettings() async {
    final preferences = await SharedPreferences.getInstance();
    final savedUrl = preferences.getString(_lastUrlKey) ?? '';
    final initialUri = Uri.tryParse(savedUrl);
    final prefix = initialUri != null && initialUri.host.isNotEmpty
        ? _credentialPrefix(initialUri)
        : null;
    final username = prefix == null
        ? null
        : await _secureStorage.read(key: '$prefix.username');
    final password = prefix == null
        ? null
        : await _secureStorage.read(key: '$prefix.password');

    final urlController = TextEditingController(text: savedUrl);
    final usernameController = TextEditingController(text: username ?? '');
    final passwordController = TextEditingController(text: password ?? '');

    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تنظیم سایت تحلیل'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: urlController,
                keyboardType: TextInputType.url,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'آدرس سایت',
                  hintText: 'https://example.com',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: usernameController,
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.username],
                decoration: const InputDecoration(labelText: 'نام کاربری'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordController,
                obscureText: true,
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'رمز عبور'),
              ),
              const SizedBox(height: 8),
              const Text(
                'اطلاعات ورود به‌صورت امن و جداگانه برای دامنه همین سایت ذخیره می‌شود. ورود خودکار فقط فرم را تکمیل می‌کند و دکمه ورود را به‌جای شما نمی‌زند.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ذخیره و باز کردن'),
          ),
        ],
      ),
    );

    if (shouldSave == true && mounted) {
      var address = urlController.text.trim();
      if (address.isNotEmpty && !address.contains('://')) {
        address = 'https://$address';
      }
      if (!_isHttpUrl(address)) {
        _showMessage('آدرس معتبر http یا https وارد کن.');
      } else {
        final uri = Uri.parse(address);
        final credentialPrefix = _credentialPrefix(uri);
        final user = usernameController.text.trim();
        final pass = passwordController.text;

        if (user.isEmpty && pass.isEmpty) {
          await _secureStorage.delete(key: '$credentialPrefix.username');
          await _secureStorage.delete(key: '$credentialPrefix.password');
        } else {
          await _secureStorage.write(
            key: '$credentialPrefix.username',
            value: user,
          );
          await _secureStorage.write(
            key: '$credentialPrefix.password',
            value: pass,
          );
        }

        await preferences.setString(_lastUrlKey, uri.toString());
        await preferences.setDouble(_scrollXKey, 0);
        await preferences.setDouble(_scrollYKey, 0);
        _restoreInitialScroll = false;
        await _webViewController.loadRequest(uri);
      }
    }

    urlController.dispose();
    usernameController.dispose();
    passwordController.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _goBack() async {
    if (_controllerReady && await _webViewController.canGoBack()) {
      await _webViewController.goBack();
      return;
    }
    if (mounted) await Navigator.of(context).maybePop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_savePageState());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_savePageState());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        automaticallyImplyLeading: false,
        title: const SizedBox.shrink(),
        leadingWidth: 48,
        leading: IconButton(
          tooltip: 'بازگشت',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.arrow_back),
          onPressed: _goBack,
        ),
        actions: [
          IconButton(
            tooltip: 'افزودن یا تغییر سایت',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add),
            onPressed: _controllerReady ? _openSiteSettings : null,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          if (_controllerReady)
            WebViewWidget(controller: _webViewController)
          else
            const Center(child: CircularProgressIndicator()),
          if (_isLoading)
            const Align(
              alignment: Alignment.topCenter,
              child: LinearProgressIndicator(minHeight: 2),
            ),
        ],
      ),
    );
  }
}
