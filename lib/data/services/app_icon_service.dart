import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/models/ojt_settings.dart';

/// Switches the Android launcher icon to match the chosen theme.
class AppIconService {
  const AppIconService();

  /// Sent for every theme that uses the standard icon.
  static const String defaultIcon = 'default';

  static const MethodChannel _channel =
      MethodChannel('com.personal.ojt.ojt_tracker/platform');

  /// Does nothing when the right icon is already showing, or on phones that
  /// cannot switch. Call it only while the app is in the background with no
  /// unsaved work open, because Android may close the app when the icon changes.
  Future<void> apply(AppThemePreset preset) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('applyAppIcon', <String, String>{
        'theme': preset.isCharm ? preset.name : defaultIcon,
      });
    } on PlatformException catch (e) {
      debugPrint('App icon not changed: ${e.message}');
    } on MissingPluginException {
      // No Android host, such as in widget tests.
    }
  }
}
