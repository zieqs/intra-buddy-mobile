import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The installed app version, read from the platform bundle so it always
/// matches `pubspec.yaml` (`version+buildNumber`).
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  if (info.buildNumber.isEmpty) return info.version;
  return '${info.version}+${info.buildNumber}';
});
