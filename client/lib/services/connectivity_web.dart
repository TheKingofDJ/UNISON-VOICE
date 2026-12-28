// Web implementation of the connectivity probe (browser fetch).
// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'speech_translation_service.dart';

HealthProbe buildProbe(Uri healthUrl) => _WebHealthProbe(healthUrl);

typedef HealthProbe = ConnectivityProbe;

class _WebHealthProbe implements ConnectivityProbe {
  _WebHealthProbe(this.healthUrl);

  final Uri healthUrl;

  @override
  Future<bool> isOnline() async {
    try {
      final request = await html.HttpRequest.request(healthUrl.toString());
      return request.status == 200 && request.responseText!.contains('"ok"');
    } catch (_) {
      // Any failure (incl. non-Exception rejections) means offline.
      return false;
    }
  }
}
