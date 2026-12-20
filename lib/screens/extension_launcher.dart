import 'package:material_ui/material_ui.dart';

import 'package:voyager/extensions/extension_models.dart';
import 'package:voyager/screens/in_app_webview_screen.dart';

/// The official in-app websites for the built-in extension integrations.
const Map<String, String> extensionWebsites = {
  'railradar': 'https://railradar.in/railradar',
  'reclaim-buses': 'https://maps.reclaim.city/buses/',
};

/// Returns the HTTPS website to show in the in-app WebView for an extension.
String? extensionWebsiteUrl(ExtensionInfo extension) {
  final mapped = extensionWebsites[extension.id];
  if (mapped != null) return mapped;
  final raw = extension.homepage.trim();
  final uri = Uri.tryParse(raw);
  if (uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty) {
    return raw;
  }
  return null;
}

/// Site name shown in the embedded WebView top bar.
String extensionWebsiteTitle(ExtensionInfo extension) {
  final name = extension.name.trim();
  if (name.isNotEmpty) return name;
  return switch (extension.id) {
    'railradar' => 'RailRadar',
    'reclaim-buses' => 'Reclaim Buses',
    _ => 'Extension',
  };
}

/// Opens an extension's website in the reusable full-screen in-app WebView.
void openExtensionWebsite(BuildContext context, ExtensionInfo extension) {
  final url = extensionWebsiteUrl(extension);
  if (url == null) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => InAppWebViewScreen(
        siteName: extensionWebsiteTitle(extension),
        url: url,
      ),
    ),
  );
}
