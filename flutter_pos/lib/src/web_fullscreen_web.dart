import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Toggles browser fullscreen when the browser supports the Fullscreen API.
/// iPad users can use the installed Home Screen app mode instead.
Future<void> toggleFullscreen() async {
  try {
    if (web.document.fullscreenElement != null) {
      await web.document.exitFullscreen().toDart;
      return;
    }
    final root = web.document.documentElement;
    if (root != null) {
      await root.requestFullscreen().toDart;
    }
  } catch (_) {
    // Some browsers (notably iOS Safari tabs) do not expose fullscreen.
    // The Home Screen standalone mode is the iPad-friendly alternative.
  }
}
