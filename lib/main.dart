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
        title: 'KASBIT Student Application',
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
  _Phase _phase = _Phase.loading; // loading = splash-like spinner; shown at startup and during a real outage check
  bool _offline = false;          // only meaningful while _phase == error
  bool _retrying = false;         // shows a spinner on the "Try again" button
  bool _signedIn = false;
  String? _pushToken;

  int _navId = 0;            // bumped on every new page load
  int? _erroredNavId;        // set only when the connection itself failed for that load (see onWebResourceError)
  Timer? _watchdog;          // a page that never finishes loading at all is treated as unavailable after this
  Timer? _errorSettle;       // brief pause before the error screen appears, in case the browser recovers by itself
  Timer? _autoRetry;         // quietly checks for recovery every 20s; does not reload the WebView
  Timer? _healthMonitor;     // checks the live portal while a page is already open
  Timer? _resumeCheck;       // lets Android restore network/WebView state before checking after unlock
  bool _healthCheckRunning = false;
  bool _webViewReady = false; // Never mount WebView until the application endpoint is confirmed healthy.
  bool _errorPending = false; // blocks late WebView callbacks from exposing IIS error pages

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
        onHttpError: (e) {
          // HttpResponseError.request is nullable and WebResourceRequest does not expose
          // isForMainFrame in the installed webview_flutter API. Match the initial document
          // URL instead, so failed images/scripts do not trigger the maintenance screen.
          final failedUri = e.request?.uri;
          final initialUri = Uri.parse(portalUrl);
          if (failedUri != null &&
              failedUri.host == initialUri.host &&
              failedUri.path == initialUri.path &&
              failedUri.query == initialUri.query) {
            _onMainFrameError();
          }
        },
        onNavigationRequest: _onNavigate,
        onPageStarted: (_) => _onPageStarted(),
        onPageFinished: (url) => _onPageFinished(url),
        onWebResourceError: (e) {
          if (e.isForMainFrame == false) return; // ignore a failed image/script; only the page itself matters
          _onMainFrameError();
        },
      ));

    final platform = _c.platform;
    if (platform is AndroidWebViewController) {
      // File upload (Post Application attachment).
      platform.setOnShowFileSelector(_pickFiles);
    }

    _setupMessaging();
    // Do not start a WebView request at launch. If IIS is stopped, WebView can briefly paint
    // IIS' raw 404 page before Flutter has a chance to cover it. Probe first, then mount/load.
    _initializePortal();
    WidgetsBinding.instance.addPostFrameCallback((_) => FlutterNativeSplash.remove());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watchdog?.cancel();
    _errorSettle?.cancel();
    _autoRetry?.cancel();
    _healthMonitor?.cancel();
    _resumeCheck?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android can kill the app at any moment once it is in the background. The sign-in cookie must already be
    // written to disk by then, or the phone can fall back to whichever older cookie it last saved - which is
    // exactly what showed a previous student's account after a quick app switch. Flushing here closes that gap.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive || state == AppLifecycleState.detached) {
      // Avoid health probes while Android has suspended the app. A probe that times out
      // during screen lock must not be mistaken for the student's phone being offline.
      _healthMonitor?.cancel();
      _resumeCheck?.cancel();
      _flushCookies();
    } else if (state == AppLifecycleState.resumed) {
      // Give Android a moment to restore Wi-Fi/mobile-data and the WebView process after
      // unlock, then quietly verify the connection without reloading a healthy page.
      _resumeCheck?.cancel();
      _resumeCheck = Timer(const Duration(milliseconds: 1500), () {
        if (!mounted) return;
        if (_phase == _Phase.error) {
          _checkForRecovery();
        } else if (_phase == _Phase.content) {
          _startHealthMonitoring();
        }
      });
    }
  }

  Future<void> _initializePortal() async {
    final phoneOnline = await _hasInternetConnection();
    if (!mounted) return;
    if (!phoneOnline) {
      _showInitialError(offline: true);
      return;
    }

    final available = await _probePortal();
    if (!mounted) return;
    if (!available) {
      _showInitialError(offline: false);
      return;
    }

    setState(() {
      _webViewReady = true;
      _phase = _Phase.loading;
    });
    await _c.loadRequest(Uri.parse(portalUrl));
  }

  void _showInitialError({required bool offline}) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.error;
      _offline = offline;
      _retrying = false;
    });
    _autoRetry?.cancel();
    _autoRetry = Timer.periodic(const Duration(seconds: 20), (_) => _checkForRecovery());
  }

  Future<bool> _probePortal() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(Uri.parse(portalUrl)).timeout(const Duration(seconds: 7));
      request.followRedirects = true;
      final response = await request.close().timeout(const Duration(seconds: 7));
      await response.drain<void>();
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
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
  // Deliberately simple and event-driven: whether a page counts as "good" is never decided by inspecting its
  // content, only by whether the connection itself succeeded. That is what makes a normal sign-in (right
  // password, wrong password, or an empty form the server rejects) always reach its real page: every one of
  // those is an ordinary page load with no connection error, so it is always shown, never second-guessed.
  void _onPageStarted() {
    _navId++;
    _errorPending = false;
    final id = _navId;
    _healthMonitor?.cancel();
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 25), () {
      if (id == _navId && _phase != _Phase.error) _beginError(id);
    });
  }

  void _onPageFinished(String? url) {
    final id = _navId;
    if (_erroredNavId == id || _errorPending) return; // this is the browser's own "page not available" page for a failed load: ignore it
    _watchdog?.cancel();
    _errorSettle?.cancel();
    _autoRetry?.cancel();
    if (!mounted) return;
    setState(() {
      _phase = _Phase.content;
      _retrying = false;
    });
    _startHealthMonitoring();
  }

  void _onMainFrameError() {
    final id = _navId;
    _erroredNavId = id;
    // Covers the browser's own error page immediately, so it is never visible, even for the half-second before
    // we are sure the problem is real.
    if (_phase != _Phase.error && mounted) setState(() => _phase = _Phase.loading);
    _beginError(id);
  }

  void _beginError(int id) {
    if (!mounted || id != _navId || _phase == _Phase.error || _errorPending) return;
    _errorPending = true;
    _healthMonitor?.cancel();
    _errorSettle?.cancel();
    // A health probe has confirmed that the application is unavailable.
    // Ignore late WebView callbacks so IIS' own 404/503 page is never exposed.
    _errorSettle = Timer(const Duration(milliseconds: 250), () => _finishError(id));
  }

  // A single DNS lookup can fail briefly when Android resumes from screen lock.
  // Check more than one host and retry once before showing the No Internet screen.
  Future<bool> _hasInternetConnection() async {
    const hosts = ['google.com', 'cloudflare.com'];
    for (var attempt = 0; attempt < 2; attempt++) {
      for (final host in hosts) {
        try {
          final result = await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
          if (result.isNotEmpty && result.first.rawAddress.isNotEmpty) return true;
        } catch (_) {
          // Try another independent host, then retry the set once.
        }
      }
      if (attempt == 0) await Future<void>.delayed(const Duration(milliseconds: 800));
    }
    return false;
  }

  Future<void> _finishError(int id) async {
    if (!mounted || id != _navId || !_errorPending) return;
    final online = await _hasInternetConnection();
    if (!mounted || id != _navId) return;
    _errorPending = false;
    setState(() {
      _phase = _Phase.error;
      _offline = !online;
      _retrying = false;
    });
    _autoRetry?.cancel();
    // Keep the native error screen completely still during an outage. A lightweight
    // HTTP probe checks recovery in the background; the WebView is loaded only once
    // the application is reachable again.
    _autoRetry = Timer.periodic(const Duration(seconds: 20), (_) => _checkForRecovery());
  }

  void _retry() {
    if (_retrying) return;
    setState(() => _retrying = true);
    _checkForRecovery(manual: true);
  }

  Future<void> _checkForRecovery({bool manual = false}) async {
    if (!mounted || _phase != _Phase.error) return;
    if (_healthCheckRunning) {
      if (manual && mounted) setState(() => _retrying = false);
      return;
    }
    _healthCheckRunning = true;
    final phoneOnline = await _hasInternetConnection();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      if (!phoneOnline) {
        if (mounted && _phase == _Phase.error && _offline != true) {
          setState(() { _offline = true; _retrying = false; });
        }
        return;
      }

      final request = await client.getUrl(Uri.parse(portalUrl)).timeout(const Duration(seconds: 7));
      request.followRedirects = true;
      final response = await request.close().timeout(const Duration(seconds: 7));
      await response.drain<void>();
      if (response.statusCode >= 200 && response.statusCode < 300 && mounted && _phase == _Phase.error) {
        // Keep the maintenance screen visible while the real page loads underneath it.
        // _onPageFinished removes it with the existing animated transition.
        _autoRetry?.cancel();
        if (!_webViewReady) {
          setState(() {
            _webViewReady = true;
            _phase = _Phase.loading;
          });
        }
        _c.loadRequest(Uri.parse(portalUrl));
      } else if (mounted && _phase == _Phase.error) {
        setState(() { _offline = false; _retrying = false; });
      }
    } catch (_) {
      if (mounted && _phase == _Phase.error) {
        setState(() { _offline = !phoneOnline; _retrying = false; });
      }
    } finally {
      client.close(force: true);
      _healthCheckRunning = false;
    }
  }

  // A WebView only reports connection errors while navigating. This lightweight probe also detects
  // IIS/server outages that happen while the student is already using an open page.
  void _startHealthMonitoring() {
    _healthMonitor?.cancel();
    _healthMonitor = Timer.periodic(const Duration(seconds: 20), (_) => _checkPortalHealth());
    _checkPortalHealth(); // check immediately after each successful page load
  }

  Future<void> _checkPortalHealth() async {
    if (!mounted || _phase != _Phase.content || _healthCheckRunning) return;
    _healthCheckRunning = true;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(Uri.parse(portalUrl)).timeout(const Duration(seconds: 7));
      request.followRedirects = true;
      final response = await request.close().timeout(const Duration(seconds: 7));
      await response.drain<void>();
      // A successful portal health check must return a 2xx response. IIS can return
      // an HTTP 404 page when the portal site is stopped or its binding falls back
      // to another IIS site; that is still a portal outage and must not be shown
      // inside the WebView as a raw IIS error page.
      if ((response.statusCode < 200 || response.statusCode >= 300) && mounted && _phase == _Phase.content) {
        final id = _navId;
        _beginError(id);
      }
    } catch (_) {
      if (mounted && _phase == _Phase.content) {
        final id = _navId;
        _beginError(id);
      }
    } finally {
      client.close(force: true);
      _healthCheckRunning = false;
    }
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
      // Every login page reports this too (nobody is signed in), so cookies must NEVER be cleared here: the login
      // page has only just received its own security cookie. The server already expires the sign-in cookies when a
      // student signs out; here we only save the cookie state to disk and stop push messages for that student.
      _flushCookies();
      if (_signedIn) {
        _signedIn = false;
        if (pushAvailable) _unregisterPush();
      }
    }
  }

  Future<void> _registerPush() async {
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission(); // Android 13+: asks the student once
      final t = await fm.getToken();
      if (t == null || !_tokenShape.hasMatch(t)) return;
      _pushToken = t;
      await _c.runJavaScript("window.kbRegisterDevice && window.kbRegisterDevice(\'$t\')");
    } catch (_) {}
  }

  Future<void> _unregisterPush() async {
    try {
      final t = _pushToken ?? await FirebaseMessaging.instance.getToken();
      if (t == null || !_tokenShape.hasMatch(t)) return;
      await _c.runJavaScript("window.kbUnregisterDevice && window.kbUnregisterDevice(\'$t\')");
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
      content: Text('${n.title ?? ""}\n${n.body ?? ""}'),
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
                  if (_webViewReady) WebViewWidget(controller: _c),
                  if (_phase != _Phase.content)
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 360),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.985, end: 1).animate(animation),
                            child: child,
                          ),
                        ),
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
            Text(offline ? 'No internet connection' : 'Application temporarily unavailable',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: navy)),
            const SizedBox(height: 10),
            Text(
              offline
                  ? 'Check your Wi-Fi or mobile data. The application will reconnect automatically.'
                  : 'We can’t connect to the application right now. The application may be under maintenance or temporarily offline. Please try again in a moment.',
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
