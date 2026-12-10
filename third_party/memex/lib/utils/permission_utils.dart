import 'dart:io' show Platform;
import 'package:permission_handler/permission_handler.dart';
import 'package:memex/utils/mavis_platform.dart';

class PermissionUtils {
  /// Check if fitness/motion permission is granted (without requesting).
  static Future<bool> isFitnessPermissionGranted() async {
    final status = MavisPlatform.isIOS
        ? await Permission.sensors.status
        : await Permission.activityRecognition.status;
    return status.isGranted || status.isLimited;
  }
}
