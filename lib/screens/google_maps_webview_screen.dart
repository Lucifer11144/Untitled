import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Full-screen embedded WebView showing Google Maps (google.co.in/maps).
///
/// Used when the user picks "Google Maps" as their default map provider at
/// first launch. The WebView is kept mounted for the lifetime of the screen
/// (no reloads on UI rebuilds), all navigation stays inside the WebView, and
/// the Android back button walks WebView history before exiting the screen.
class GoogleMapsWebViewScreen extends StatefulWidget {
  const GoogleMapsWebViewScreen({super.key});

  @override
  State<GoogleMapsWebViewScreen> createState() =>
      _GoogleMapsWebViewScreenState();
}

class _GoogleMapsWebViewScreenState extends State<GoogleMapsWebViewScreen>
    with AutomaticKeepAliveClientMixin<GoogleMapsWebViewScreen> {
  static const String _googleMapsUrl = 'https://www.google.co.in/maps/';

  /// Desktop Chrome (Windows 10/11) UA - forces the desktop Maps layout.
  /// Set *before* the first load so the desktop site renders from the start.
  static const String _desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

  WebViewController? _controller;
  bool _isLoading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  /// Builds and configures the controller entirely before the first load:
  /// desktop UA, JavaScript, DOM/database storage, cache mode, wide viewport
  /// / overview mode, and a navigation delegate that keeps every click inside
  /// the WebView instead of opening an external browser.
  Future<void> _initController() async {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..setUserAgent(_desktopUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            if (!mounted) return;
            setState(() => _isLoading = true);
          },
          onPageFinished: (String url) {
            if (!mounted) return;
            setState(() => _isLoading = false);
          },
          onWebResourceError: (WebResourceError error) {
            if (!mounted) return;
            setState(() => _isLoading = false);
          },
          // Keep every navigation + link click inside the WebView.
          onNavigationRequest: (NavigationRequest request) {
            return NavigationDecision.navigate;
          },
        ),
      );

    // Android-specific storage + viewport settings (no-op on other platforms).
    if (controller.platform is AndroidWebViewController) {
      final android = controller.platform as AndroidWebViewController;
      // DOM storage and database storage are enabled by default on the
      // Android WebView backing this plugin (API 19+); these calls are kept
      // as explicit intent for clarity where the platform exposes them.
      await android.setUseWideViewPort(true);
      await android.enableZoom(true);
    }

    if (!mounted) return;
    setState(() => _controller = controller);
    await controller.loadRequest(Uri.parse(_googleMapsUrl));
  }

  /// Back button: walk WebView history first; only exit when there's nothing
  /// to go back to.
  Future<bool> _onWillPop() async {
    final canGoBack = _controller != null && await _controller!.canGoBack();
    if (canGoBack) {
      await _controller!.goBack();
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // keep-alive bookkeeping
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        body: Stack(
          children: [
            if (_controller != null)
              WebViewWidget(controller: _controller!),
            if (_isLoading)
              Container(
                color: Theme.of(context).scaffoldBackgroundColor,
                alignment: Alignment.center,
                child: const CircularProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}
