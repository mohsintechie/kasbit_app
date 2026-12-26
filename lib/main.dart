import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'config.dart';

const navy = Color(0xFF0E1C33);
const pageBg = Color(0xFFF7F5F0);

/// True when the app was built with firebase/google-services.json (push notifications available).
bool pushAvailable = false;

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // Keep the native splash (logo on navy) until the portal has loaded, so there is no blank screen.
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: navy,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: pageBg,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  try {
    await Firebase.initializeApp();
    pushAvailable = true;
  } catch (_) {
    pushAvailable = false; // built without Firebase config: the app works, only notifications are off
  }
  runApp(const KasbitApp());
}

class KasbitApp extends StatelessWidget {
  const KasbitApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'KASBIT Portal',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: navy),
          scaffoldBackgroundColor: pageBg,
        ),
        home: const PortalPage(),
      );
}


class PortalPage extends StatefulWidget {
  const PortalPage({super.key});

  @override
  State<PortalPage> createState() => _PortalPageState();
}

enum _Phase { loading, content, error }

class _PortalPageState extends State<PortalPage> with WidgetsBindingObserver {
  late final WebViewController _c;
  _Phase _phase = _Phase.loading; // loading = splash-like spinner (first load AND whenever a page is unconfirmed)
  bool _offline = false;          // only meaningful while _phase == error
  bool _retrying = false;         // shows a spinner on the "Try again" button
  bool _signedIn = false;
  String? _pushToken;

  int _navId = 0;          // bumped on every new page load; a late check only acts if it is still the latest
  Timer? _watchdog;        // a page that never finishes loading is treated as broken after this
  Timer? _settle;          // short grace period in case a bad-looking page is about to redirect itself
  Timer? _autoRetry;       // retries the portal every 20s while the error screen is showing

  static const _cookieChannel = MethodChannel('kasbit/cookies');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(navy) // matches the loading overlay, so there is no flash of a different colour underneath it
      ..enableZoom(false)
      // The portal pages tell the app when a student signs in or out (needed for push notifications and for
      // flushing the sign-in cookie to disk straight away, see _flushCookies).
      ..addJavaScriptChannel('KasbitApp', onMessageReceived: (JavaScriptMessage m) => _onPage(m.message))
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigate,
        onPageStarted: (_) => _onPageStarted(),
        onPageFinished: (url) => _onPageFinished(url),
        onWebResourceError: (e) {
          if (e.isForMainFrame == false) return; // ignore failed images/scripts, only a failed page matters
          _onPageFinished(null); // the page did not load: treat it the same way as a page that loaded but looks wrong
        },
      ));

    final platform = _c.platform;
    if (platform is AndroidWebViewController) {
      // File upload (Post Application attachment).
      platform.setOnShowFileSelector(_pickFiles);
    }

    _setupMessaging();
    _c.loadRequest(Uri.parse(portalUrl));
    // The native splash (set up in main()) is removed immediately: our own loading overlay below looks identical
    // (same logo, same navy background), so the handover between the two is invisible.
    WidgetsBinding.instance.addPostFrameCallback((_) => FlutterNativeSplash.remove());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watchdog?.cancel();
    _settle?.cancel();
    _autoRetry?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android can kill the app at any moment once it is in the background. The sign-in cookie must already be
    // written to disk by then, or the phone can fall back to whichever older cookie it last saved - which is
    // exactly what showed a previous student's account after a quick app switch. Flushing here closes that gap.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive || state == AppLifecycleState.detached) {
      _flushCookies();
    }
  }

  Future<void> _flushCookies() async {
    try {
      await _cookieChannel.invokeMethod('flush');
    } catch (_) {
      // Older/rebuilt app without the native side, or a platform other than Android: nothing to do.
    }
  }

  // ---------- page state: loading / content / error ----------
  void _onPageStarted() {
    _navId++;
    final id = _navId;
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 25), () => _resolve(false, id));
  }

  Future<void> _onPageFinished(String? url) async {
    _watchdog?.cancel();
    final id = _navId;
    if (await _pageLooksGood(url)) {
      _resolve(true, id);
      return;
    }
    // Cover a broken page immediately so it is never visible, even while we double-check it below.
    if (_phase == _Phase.content && mounted) setState(() => _phase = _Phase.loading);
    // Give the page a brief moment in case it is about to redirect itself onward.
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 600), () async {
      if (id != _navId) return; // a newer page has already started loading: this result is stale
      final stillBad = !(await _pageLooksGood(await _c.currentUrl()));
      _resolve(!stillBad, id);
    });
  }

  /// A real portal page always contains <main class="app">; the login/splash pages count too, and so does /Privacy,
  /// which uses a different layout. Anything else (an ASP.NET error page, an IIS error, a blank page, a browser
  /// network-error page) is "not good".
  Future<bool> _pageLooksGood(String? url) async {
    final u = url == null ? null : Uri.tryParse(url);
    if (u == null || u.host != portalHost) return false;
    if (u.path.toLowerCase().startsWith('/privacy')) return true;
    try {
      final r = await _c.runJavaScriptReturningResult("document.querySelector('main.app') ? 'ok' : 'bad'");
      return r.toString().contains('ok');
    } catch (_) {
      return false;
    }
  }

  Future<void> _resolve(bool good, int id) async {
    if (!mounted || id != _navId) return;
    _watchdog?.cancel();
    if (good) {
      _autoRetry?.cancel();
      setState(() {
        _phase = _Phase.content;
        _retrying = false;
      });
      return;
    }
    var online = true;
    try {
      final r = await InternetAddress.lookup('google.com').timeout(const Duration(seconds: 3));
      online = r.isNotEmpty && r.first.rawAddress.isNotEmpty;
    } catch (_) {
      online = false;
    }
    if (!mounted || id != _navId) return;
    setState(() {
      _phase = _Phase.error;
      _offline = !online;
      _retrying = false;
    });
    _autoRetry?.cancel();
    _autoRetry = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted || _phase != _Phase.error) {
        _autoRetry?.cancel();
        return;
      }
      setState(() => _retrying = true);
      _c.loadRequest(Uri.parse(portalUrl));
    });
  }

  void _retry() {
    setState(() => _retrying = true);
    _c.loadRequest(Uri.parse(portalUrl));
  }

  Future<NavigationDecision> _onNavigate(NavigationRequest r) async {
    final uri = Uri.tryParse(r.url);
    if (uri == null) return NavigationDecision.prevent;
    final web = uri.scheme == 'https' || uri.scheme == 'http';
    if (web && uri.host == portalHost) return NavigationDecision.navigate;
    if (!r.isMainFrame) return NavigationDecision.navigate;
    if (uri.scheme == 'about' || uri.scheme == 'data' || uri.scheme == 'blob') return NavigationDecision.navigate;
    // Other websites, mailto:, tel: ... open outside the app.
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    return NavigationDecision.prevent;
  }

  Future<List<String>> _pickFiles(FileSelectorParams params) async {
    try {
      // file_picker 13: static call, returns a list (empty when the user cancels).
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf', 'docx'],
      );
      if (files.isEmpty || files.first.path == null) return <String>[];
      return <String>[Uri.file(files.first.path!).toString()];
    } catch (_) {
      return <String>[];
    }
  }

  // ---------- push notifications ----------
  static final RegExp _tokenShape = RegExp(r'^[A-Za-z0-9:_\-]+$');

  void _onPage(String msg) {
    if (msg == 'signed-in') {
      _signedIn = true;
      _flushCookies(); // the sign-in cookie must survive the app being killed a moment later
      if (pushAvailable) _registerPush();
    } else if (msg == 'signed-out') {
      _signedIn = false;
      _handleSignOut();
    }
  }

  Future<void> _handleSignOut() async {
    // Clears this phone's cookie jar straight away (in memory) and writes it to disk at once: the next student
    // to sign in on this phone must never see the previous student's session, even if the app is closed instantly.
    try {
      await WebViewCookieManager().clearCookies();
    } catch (_) {}
    await _flushCookies();
    if (pushAvailable) await _unregisterPush();
  }

  Future<void> _registerPush() async {
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission(); // Android 13+: asks the student once
      final t = await fm.getToken();
      if (t == null || !_tokenShape.hasMatch(t)) return;
      _pushToken = t;
      await _c.runJavaScript("window.kbRegisterDevice && window.kbRegisterDevice('$t')");
    } catch (_) {}
  }

  Future<void> _unregisterPush() async {
    try {
      final t = _pushToken ?? await FirebaseMessaging.instance.getToken();
      if (t == null || !_tokenShape.hasMatch(t)) return;
      await _c.runJavaScript("window.kbUnregisterDevice && window.kbUnregisterDevice('$t')");
    } catch (_) {}
  }

  void _setupMessaging() {
    if (!pushAvailable) return;
    FirebaseMessaging.instance.onTokenRefresh.listen((t) { // firebase_messaging 17: instance member
      _pushToken = t;
      if (_signedIn) _registerPush();
    });
    FirebaseMessaging.onMessage.listen(_showForeground);          // app is open
    FirebaseMessaging.onMessageOpenedApp.listen(_openFromMessage); // tapped while in the background
    FirebaseMessaging.instance.getInitialMessage().then((m) {      // tapped while the app was closed
      if (m != null) _openFromMessage(m);
    });
  }

  void _showForeground(RemoteMessage m) {
    final n = m.notification;
    if (n == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${n.title ?? ''}\n${n.body ?? ''}'),
      action: SnackBarAction(label: 'Open', onPressed: () => _openFromMessage(m)),
    ));
  }

  void _openFromMessage(RemoteMessage m) {
    final p = m.data['path'];
    if (p is String && p.startsWith('/')) {
      _c.loadRequest(Uri.parse(portalUrl).resolve(p)); // always on the portal's own host
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottomPad = mq.viewInsets.bottom > 0 ? 0.0 : mq.viewPadding.bottom;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (_phase == _Phase.content && await _c.canGoBack()) {
          await _c.goBack();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: navy,
        body: Column(
          children: [
            Container(height: mq.viewPadding.top, color: navy),
            Expanded(
              child: Stack(
                children: [
                  WebViewWidget(controller: _c),
                  if (_phase != _Phase.content)
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: _phase == _Phase.error
                            ? _ErrorView(key: const ValueKey('error'), offline: _offline, busy: _retrying, onRetry: _retry)
                            : const _LoadingView(key: ValueKey('loading')),
                      ),
                    ),
                ],
              ),
            ),
            Container(height: bottomPad, color: pageBg),
          ],
        ),
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView({super.key});

  @override
  Widget build(BuildContext context) => Container(
        color: navy,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 110,
              height: 110,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFD9A21B), width: 4),
              ),
              child: Image.asset('assets/logo.png'),
            ),
            const SizedBox(height: 24),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
            ),
          ],
        ),
      );
}

class _ErrorView extends StatelessWidget {
  final bool offline;
  final bool busy;
  final VoidCallback onRetry;
  const _ErrorView({super.key, required this.offline, required this.busy, required this.onRetry});

  @override
  Widget build(BuildContext context) => Container(
        color: pageBg,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 110,
              height: 110,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFD9A21B), width: 4),
              ),
              child: Image.asset('assets/logo.png'),
            ),
            const SizedBox(height: 24),
            Icon(offline ? Icons.wifi_off_rounded : Icons.build_circle_outlined, size: 34, color: const Color(0xFFE4771C)),
            const SizedBox(height: 10),
            Text(offline ? 'No internet connection' : 'Under maintenance',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: navy)),
            const SizedBox(height: 10),
            Text(
              offline
                  ? 'Check your Wi-Fi or mobile data. KASBIT Portal will reconnect by itself.'
                  : 'KASBIT Portal is being updated or is temporarily unavailable. It will reconnect by itself.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.5, color: Color(0xFF5F6B7F)),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: navy,
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: busy ? null : onRetry,
                child: busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : const Text('Try again'),
              ),
            ),
          ],
        ),
      );
}
