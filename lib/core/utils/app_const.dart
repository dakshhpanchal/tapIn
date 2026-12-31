import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:opennutritracker/core/utils/env.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppConst {
  static const userAgentAppName = "tapIn";

  /// Whether crash reports have somewhere to go. A build made with the
  /// placeholder address offers no choice about them and sends none.
  static bool get crashReportsAvailable =>
      debugCrashReportsAvailable ?? _isRealHost(Env.sentryDns);

  static bool _isRealHost(String address) {
    final host = Uri.tryParse(address)?.host ?? '';
    return host.isNotEmpty && !host.contains('placeholder');
  }

  @visibleForTesting
  static bool? debugCrashReportsAvailable;

  static const platformNameAndroid = "Android";
  static const platformNameIOS = "iOS";
  static const supportEmail = "support@tapinfit.in";
  static const sourceCodeUrl = "https://github.com/dakshhpanchal/tapIn";

  static Future<String> getVersionNumber() async {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();
    return packageInfo.version;
  }

  static String getPlatformName() {
    if (Platform.isAndroid) {
      return platformNameAndroid;
    } else if (Platform.isIOS) {
      return platformNameIOS;
    } else {
      return "";
    }
  }

  static Future<String> getUserAgentString() async {
    final versionNumber = await getVersionNumber();
    final platformVersion = getPlatformName();
    // Open Food Facts asks for `AppName/Version (contact or URL)`.
    return '$userAgentAppName/$versionNumber ($platformVersion; $sourceCodeUrl)';
  }
}
