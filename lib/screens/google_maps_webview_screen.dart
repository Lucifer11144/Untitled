import 'package:flutter/services.dart';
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

  static const MethodChannel _androidIntentChannel =
      MethodChannel('voyager/google_maps_intent');

  WebViewController? _controller;
  bool _isLoading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  /// Builds and configures the controller before the first load, retaining
  /// Android's native mobile user-agent and keeping web navigation in-app.
  Future<void> _initController() async {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000));

    controller.setNavigationDelegate(
      NavigationDelegate(
        onPageStarted: (String url) {
          if (!mounted) return;
          setState(() => _isLoading = true);
        },
        onPageFinished: (String url) {
          if (!mounted) return;
          controller.runJavaScript('''
            (function() {
              let viewport = document.querySelector('meta[name="viewport"]');
              if (!viewport) {
                viewport = document.createElement('meta');
                viewport.name = 'viewport';
                document.head.appendChild(viewport);
              }
              viewport.setAttribute(
                'content',
                'width=device-width, initial-scale=1.0, viewport-fit=cover'
              );
            })();
          ''');
          setState(() => _isLoading = false);
        },
        onWebResourceError: (WebResourceError error) {
          if (!mounted) return;
          setState(() => _isLoading = false);
        },
        onNavigationRequest: (NavigationRequest request) async {
          if (!request.url.startsWith('intent://')) {
            return NavigationDecision.navigate;
          }

          String? fallbackUrl;
          if (controller.platform is AndroidWebViewController) {
            try {
              fallbackUrl = await _androidIntentChannel.invokeMethod<String>(
                'openMapsIntent',
                request.url,
              );
            } on PlatformException {
              fallbackUrl = _fallbackFromIntentUrl(request.url);
            } on MissingPluginException {
              fallbackUrl = _fallbackFromIntentUrl(request.url);
            }
          } else {
            fallbackUrl = _fallbackFromIntentUrl(request.url);
          }

          if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
            await controller.loadRequest(Uri.parse(fallbackUrl));
          }
          return NavigationDecision.prevent;
        },
      ),
    );

    // Android-specific storage + viewport settings (no-op on other platforms).
    if (controller.platform is AndroidWebViewController) {
      final android = controller.platform as AndroidWebViewController;
      // DOM storage and database storage are enabled by default on the
      // Android WebView backing this plugin (API 19+); these calls are kept
      // as explicit intent for clarity where the platform exposes them.
      await android.setUseWideViewPort(false);
      await android.enableZoom(true);
      await android.setMediaPlaybackRequiresUserGesture(false);
    }

    if (!mounted) return;
    setState(() => _controller = controller);
    await controller.loadRequest(Uri.parse(_googleMapsUrl));
  }

  /// For non-Android hosts or native-handler failures, keep the target inside
  /// this WebView using Google's fallback URL or the HTTPS equivalent.
  String? _fallbackFromIntentUrl(String url) {
    final fallbackMatch = RegExp(
      r'(?:^|;)S\.browser_fallback_url=([^;]+)',
    ).firstMatch(url);
    if (fallbackMatch != null) {
      return Uri.decodeComponent(fallbackMatch.group(1)!);
    }

    final target = RegExp(r'^intent://([^#]+)').firstMatch(url)?.group(1);
    return target == null ? null : 'https://$target';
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _onWillPop();
        if (!shouldPop || !context.mounted) return;
        Navigator.of(context).pop();
      },
      child: SafeArea(
        left: true,
        top: true,
        right: true,
        bottom: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SizedBox(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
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
          },
        ),
      ),
    );
  }
}
