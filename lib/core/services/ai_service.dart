import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:voyager/core/state/app_settings.dart';
import 'package:voyager/core/services/secret_store.dart';

class AiAssistantService {
  AiAssistantService(this._secrets);

  final SecretStore _secrets;

  Future<String> reply(String input, AppSettings settings) async {
    final remote = await _remoteReply(input, settings);
    if (remote != null) return remote;
    return _localReply(input, settings);
  }

  Future<String?> _remoteReply(String input, AppSettings settings) async {
    final prompt = '''
You are voyager's in-app map assistant. Answer only about this app, maps,
accessibility settings, routes, traffic, storage, and privacy. Be concise,
warm, and practical. Do not invent live data. If a provider key is missing,
say so and point to Settings.

User question: $input
''';

    final openAi = await _secrets.read(SecretStore.openAiKey);
    if (openAi != null && openAi.isNotEmpty) {
      try {
        final response = await http
            .post(
              Uri.parse('https://api.openai.com/v1/chat/completions'),
              headers: {
                'Authorization': 'Bearer $openAi',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'model': 'gpt-4o-mini',
                'messages': [
                  {'role': 'user', 'content': prompt},
                ],
                'max_tokens': 220,
              }),
            )
            .timeout(const Duration(seconds: 18));
        if (response.statusCode == 200) {
          final payload = jsonDecode(response.body) as Map<String, dynamic>;
          final choices = payload['choices'] as List?;
          if (choices != null && choices.isNotEmpty) {
            final message = (choices.first as Map)['message'] as Map?;
            final content = message?['content']?.toString();
            if (content != null && content.trim().isNotEmpty) {
              return content.trim();
            }
          }
        }
      } catch (_) {
        // Fall back to local help.
      }
    }

    final hf = await _secrets.read(SecretStore.huggingFaceKey);
    if (hf != null && hf.isNotEmpty) {
      try {
        final response = await http
            .post(
              Uri.parse(
                'https://api-inference.huggingface.co/models/Qwen/Qwen2.5-0.5B-Instruct',
              ),
              headers: {
                'Authorization': 'Bearer $hf',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'inputs': prompt,
                'parameters': {'max_new_tokens': 220, 'return_full_text': false},
              }),
            )
            .timeout(const Duration(seconds: 18));
        if (response.statusCode == 200) {
          final payload = jsonDecode(response.body);
          if (payload is List && payload.isNotEmpty && payload.first is Map) {
            final text = (payload.first as Map)['generated_text']?.toString();
            if (text != null && text.trim().isNotEmpty) {
              return text.trim();
            }
          }
        }
      } catch (_) {
        // Fall back to local help.
      }
    }

    final gemini = await _secrets.read(SecretStore.geminiKey);
    if (gemini != null && gemini.isNotEmpty) {
      try {
        final response = await http
            .post(
              Uri.parse(
                'https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=$gemini',
              ),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'contents': [
                  {
                    'parts': [
                      {'text': prompt},
                    ],
                  }
                ],
              }),
            )
            .timeout(const Duration(seconds: 18));
        if (response.statusCode == 200) {
          final payload = jsonDecode(response.body) as Map<String, dynamic>;
          final candidates = payload['candidates'] as List?;
          if (candidates != null && candidates.isNotEmpty) {
            final content = (candidates.first as Map)['content'] as Map?;
            final parts = content?['parts'] as List?;
            if (parts != null && parts.isNotEmpty) {
              final text = (parts.first as Map)['text']?.toString();
              if (text != null && text.trim().isNotEmpty) return text.trim();
            }
          }
        }
      } catch (_) {
        // Fall back to local help.
      }
    }
    return null;
  }

  String _localReply(String input, AppSettings settings) {
    final q = input.toLowerCase();
    if (q.contains('high contrast') || q.contains('contrast')) {
      return 'Open Settings → Accessibility and turn on High contrast. '
          'It strengthens text, borders, and focus rings across the app. '
          'You can also adjust it from Appearance with the colour bars.';
    }
    if (q.contains('text') || q.contains('font') || q.contains('read')) {
      final scale = (settings.textScale * 100).round();
      return 'Your text is currently at $scale%. '
          'Go to Settings → Accessibility → Text size to choose a larger scale. '
          'The onboarding recommendations can set this for you too.';
    }
    if (q.contains('screen reader') || q.contains('talkback') || q.contains('voiceover')) {
      return 'voyager labels map controls, settings, and onboarding for screen readers. '
          'Enable Screen reader hints in Settings → Accessibility for more spoken detail. '
          'The map also has a “Nearby places” list alternative to the visual map.';
    }
    if (q.contains('route') || q.contains('direction') || q.contains('walk')) {
      return 'Use the search bar to choose a destination, then tap the route card. '
          'For step-free or wheelchair routes, add your ORS key in Settings → Map data → Routing. '
          'Without a key I can show a preview, but not a verified accessible route.';
    }
    if (q.contains('traffic')) {
      return 'The Traffic layout shows a clean notice until a TomTom key is added. '
          'Add it in Settings → Map data → Traffic. Once the key is valid, live flow '
          'and incidents appear without changing the map layout.';
    }
    if (q.contains('offline') || q.contains('download')) {
      return 'Offline maps live in Settings → Storage. Download a region before you travel; '
          'the local assistant model can also be managed in Settings → AI Assistant.';
    }
    if (q.contains('privacy') || q.contains('data')) {
      return 'Your routes and chats stay on-device by default. Provider keys are stored in '
          'secure storage, not in the database. If you add a cloud AI key, only the text '
          'you send is shared with that provider.';
    }
    if (q.contains('model') || q.contains('assistant')) {
      final status = settings.modelDownloaded
          ? 'The local model is ready (${settings.modelSizeMb.round()} MB).'
          : 'The local model is not downloaded yet. You can download it in Settings → AI Assistant, or skip and use built-in help.';
      return '$status I can help with app features, accessibility settings, routes, traffic, and storage.';
    }
    if (q.contains('theme') || q.contains('colour') || q.contains('color')) {
      return 'Open Settings → Appearance. Each square colour bar edits one semantic token. '
          'The default is strict monochrome; “Reset to monochrome” restores it.';
    }
    if (q.contains('emergency') || q.contains('medical')) {
      return 'I can’t provide emergency or medical advice. Please contact local emergency services. '
          'I can help you find your way around voyager.';
    }
    return 'I can help with voyager’s accessibility settings, map layouts, routes, traffic, '
        'offline maps, storage, and privacy. Try asking “How do I enable high contrast?” '
        'or “Why is traffic not showing?”.';
  }
}

