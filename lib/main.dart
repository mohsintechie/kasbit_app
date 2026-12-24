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

class _PortalPageState extends State<PortalPage> {
  late final WebViewController _c;
  bool _failed = false;
  bool _splashGone = false;
  bool _signedIn = false;
  String? _pushToken;

  @override
  void initState() {
    super.initState();

    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(pageBg)
      ..enableZoom(false)
      // The portal pages tell the app when a student signs in or out (needed for push notifications).
      ..addJavaScriptChannel('KasbitApp', onMessageReceived: (JavaScriptMessage m) => _onPage(m.message))
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigate,
        onPageStarted: (_) {
          if (_failed && mounted) setState(() => _failed = false);
        },
        onPageFinished: (_) => _removeSplash(),
        onWebResourceError: (e) {
          if (e.isForMainFrame == false) return; // ignore failed images/scripts, only a failed page matters
          if (mounted) setState(() => _failed = true);
          _removeSplash();
        },
      ));

    final platform = _c.platform;
    if (platform is AndroidWebViewController) {
      // File upload (Post Application attachment).
      platform.setOnShowFileSelector(_pickFiles);
    }

    _setupMessaging();
    _c.loadRequest(Uri.parse(portalUrl));
    // Safety: never keep the splash forever on a very slow connection.
    Future.delayed(const Duration(seconds: 12), _removeSplash);
  }

  // ---------- push notifications ----------
  static final RegExp _tokenShape = RegExp(r'^[A-Za-z0-9:_\-]+$');

  void _onPage(String msg) {
    if (!pushAvailable) return;
    if (msg == 'signed-in') {
      _signedIn = true;
      _registerPush();
    } else if (msg == 'signed-out') {
      _signedIn = false;
      _unregisterPush();
    }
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
   FirebaseMessaging.instance.onTokenRefresh.listen((t) {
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

  void _removeSplash() {
    if (_splashGone) return;
    _splashGone = true;
    FlutterNativeSplash.remove();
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

  void _retry() {
    setState(() => _failed = false);
    _c.loadRequest(Uri.parse(portalUrl));
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottomPad = mq.viewInsets.bottom > 0 ? 0.0 : mq.viewPadding.bottom;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (!_failed && await _c.canGoBack()) {
          await _c.goBack();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: pageBg,
        body: Column(
          children: [
            Container(height: mq.viewPadding.top, color: navy),
            Expanded(
              child: Stack(
                children: [
                  WebViewWidget(controller: _c),
                  if (_failed) _ErrorView(onRetry: _retry),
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

class _ErrorView extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorView({required this.onRetry});

  @override
  Widget build(BuildContext context) => Container(
        color: pageBg,
        width: double.infinity,
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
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
            const Text('No connection',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: navy)),
            const SizedBox(height: 10),
            const Text(
              'The KASBIT Student Portal could not be reached. Check your internet connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.5, color: Color(0xFF5F6B7F)),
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
                onPressed: onRetry,
                child: const Text('Try again'),
              ),
            ),
          ],
        ),
      );
}
