/// Connectivity probe used by the router. Platform-split implementation:
/// dart:io HttpClient on mobile, browser fetch on web.
library;


export 'connectivity_io.dart' if (dart.library.html) 'connectivity_web.dart';
