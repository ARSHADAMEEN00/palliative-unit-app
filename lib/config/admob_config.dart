import 'package:flutter/foundation.dart';

abstract final class AdMobConfig {
  static const androidAppId = 'ca-app-pub-1082683285205223~2216251092';
  static const iosAppId = 'ca-app-pub-1082683285205223~8724189781';

  static const androidNativeAdUnitId = 'ca-app-pub-1082683285205223/1754758659';
  static const iosNativeAdUnitId = 'ca-app-pub-1082683285205223/4784028471';

  static String get nativeAdUnitId =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? iosNativeAdUnitId
          : androidNativeAdUnitId;

  static bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
}
