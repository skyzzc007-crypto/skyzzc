import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CupfoxApp());
}

class CupfoxApp extends StatelessWidget {
  const CupfoxApp({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF18B89A);
    return MaterialApp(
      title: '茶杯狐影视',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF101318),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF101318),
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
      ),
      home: const CupfoxHomePage(),
    );
  }
}

class CupfoxHomePage extends StatefulWidget {
  const CupfoxHomePage({super.key});

  @override
  State<CupfoxHomePage> createState() => _CupfoxHomePageState();
}

class _CupfoxHomePageState extends State<CupfoxHomePage> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _hasError = false;
  bool _canGoBack = false;
  bool _canGoForward = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF101318))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            setState(() => _progress = progress);
          },
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _hasError = false;
              _progress = 0;
            });
          },
          onPageFinished: (_) => _refreshNavigationState(),
          onWebResourceError: (error) {
            if (!mounted || !error.isForMainFrame!) return;
            setState(() => _hasError = true);
          },
          onNavigationRequest: (request) {
            // Keep the site and its linked catalog/playback pages in the same
            // WebView so search, detail pages, episode lists and source links
            // retain the original website behavior.
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse('https://cupfoxx.com/'));
  }

  Future<void> _refreshNavigationState() async {
    final back = await _controller.canGoBack();
    final forward = await _controller.canGoForward();
    if (!mounted) return;
    setState(() {
      _canGoBack = back;
      _canGoForward = forward;
      _progress = 100;
    });
  }

  Future<bool> _handleBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
      await _refreshNavigationState();
      return false;
    }
    return true;
  }

  Future<void> _reload() async {
    setState(() => _hasError = false);
    await _controller.reload();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop) {
          final shouldExit = await _handleBack();
          if (shouldExit && mounted) {
            Navigator.of(context).maybePop();
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 16,
          title: const Row(
            children: [
              Icon(Icons.movie_filter_rounded, color: Color(0xFF18B89A)),
              SizedBox(width: 9),
              Text(
                '茶杯狐影视',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '后退',
              onPressed: _canGoBack
                  ? () async {
                      await _controller.goBack();
                      await _refreshNavigationState();
                    }
                  : null,
              icon: const Icon(Icons.arrow_back),
            ),
            IconButton(
              tooltip: '前进',
              onPressed: _canGoForward
                  ? () async {
                      await _controller.goForward();
                      await _refreshNavigationState();
                    }
                  : null,
              icon: const Icon(Icons.arrow_forward),
            ),
            IconButton(
              tooltip: '刷新',
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(2),
                  child: LinearProgressIndicator(
                    value: _progress / 100,
                    minHeight: 2,
                    backgroundColor: Colors.white12,
                    color: const Color(0xFF18B89A),
                  ),
                )
              : null,
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_hasError)
              Positioned.fill(
                child: ColoredBox(
                  color: const Color(0xFF101318),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.wifi_off_rounded,
                            size: 48,
                            color: Colors.white54,
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            '网页暂时无法加载',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '请检查网络连接后重试。网站内容和播放线路由 cupfoxx.com 实际提供。',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white60),
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh),
                            label: const Text('重新加载'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
