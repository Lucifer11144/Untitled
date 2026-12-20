import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Reusable full-screen in-app WebView for extension websites.
///
/// JavaScript and DOM storage are enabled through the Android WebView
/// controller. Navigation stays inside this WebView: http/https links load
/// here and external app schemes are blocked, so nothing bounces out to
/// Chrome, a Custom Tab, or another app. The system/top-bar back action walks
/// WebView history before closing the screen.
class InAppWebViewScreen extends StatefulWidget {
  const InAppWebViewScreen({
    super.key,
    required this.siteName,
    required this.url,
  });

  final String siteName;
  final String url;

  @override
  State<InAppWebViewScreen> createState() => _InAppWebViewScreenState();
}

class _InAppWebViewScreenState extends State<InAppWebViewScreen> {
  WebViewController? _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  Future<void> _initController() async {
    final controller = WebViewController()
      // JavaScriptMode.unrestricted maps to Android WebView's
      // `settings.javaScriptEnabled = true`.
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFFFFFF));

    // webview_flutter_android creates its Android WebView with
    // `settings.domStorageEnabled = true` (and localStorage enabled).
    controller.setNavigationDelegate(
      NavigationDelegate(
        onPageStarted: (String url) {
          if (!mounted) return;
          setState(() => _loading = true);
        },
        onPageFinished: (String url) {
          if (!mounted) return;
          setState(() => _loading = false);
          // Keep target=_blank / window.open links inside this same WebView.
          controller.runJavaScript('''
            (function() {
              document.querySelectorAll('a[target="_blank"]').forEach(function(a) {
                a.removeAttribute('target');
              });
              window.open = function(url) {
                if (url) window.location.href = url;
                return window;
              };
            })();
          ''');
        },
        onWebResourceError: (WebResourceError error) {
          if (!mounted) return;
          setState(() => _loading = false);
        },
        onNavigationRequest: (NavigationRequest request) {
          final uri = Uri.tryParse(request.url);
          final scheme = uri?.scheme.toLowerCase();
          if (scheme == 'http' ||
              scheme == 'https' ||
              scheme == 'about' ||
              scheme == 'data' ||
              scheme == 'blob') {
            return NavigationDecision.navigate;
          }
          // Never hand off to an external browser or another app.
          return NavigationDecision.prevent;
        },
      ),
    );

    if (!mounted) return;
    setState(() => _controller = controller);
    await controller.loadRequest(Uri.parse(widget.url));
  }

  Future<void> _handleBack() async {
    final controller = _controller;
    if (controller != null && await controller.canGoBack()) {
      await controller.goBack();
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _reload() {
    final controller = _controller;
    if (controller == null) return;
    setState(() => _loading = true);
    controller.reload();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back or close',
            onPressed: _handleBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(
            widget.siteName,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'Reload',
              onPressed: _controller == null ? null : _reload,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_controller != null) WebViewWidget(controller: _controller!),
            if (_loading)
              const IgnorePointer(
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}
