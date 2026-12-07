/// Funzioni che cambiano fra telefono e browser.
library;

export 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart';
export 'types.dart';
