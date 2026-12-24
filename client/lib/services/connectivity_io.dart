import 'dart:convert';
import 'dart:io';

import 'speech_translation_service.dart';

HealthProbe buildProbe(Uri healthUrl) => _IoHealthProbe(healthUrl);

typedef HealthProbe = ConnectivityProbe;

class _IoHealthProbe implements ConnectivityProbe {
  _IoHealthProbe(this.healthUrl);

  final Uri healthUrl;

  @override
  Future<bool> isOnline() async {
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
      final request = await client.getUrl(healthUrl).timeout(const Duration(seconds: 2));
      final response = await request.close().timeout(const Duration(seconds: 2));
      final body = await response.transform(utf8.decoder).join();
      client.close();
      return response.statusCode == 200 && body.contains('"ok"');
    } catch (_) {
      // Any failure (incl. non-Exception rejections) means offline.
      return false;
    }
  }
}
