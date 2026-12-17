import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/app_models.dart';

/// Version compiled into the app; the build script passes `--dart-define`.
const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '4.6.4',
);

const String _kReleaseApiUrl =
    'https://api.github.com/repos/a331412666/kuaiwang-app/releases/latest';

/// Mirror hosts tried in order when the canonical GitHub release asset host is
/// unreachable. The APK is still verified against the release SHA-256 digest
/// before installation, so a mirror cannot substitute other content.
const List<String> kUpdateDownloadMirrors = <String>[
  'https://gh-proxy.com/',
  'https://gh-proxy.org/',
  'https://ghproxy.net/',
  'https://cdn.gh-proxy.com/',
];

class ReleaseInfo {
  const ReleaseInfo({required this.tag, required this.url, this.package});

  final String tag;
  final String url;
  final UpdatePackage? package;
}

final RegExp _kSha256Hex = RegExp(r'^[0-9a-f]{64}$');

String? _variantForAssetName(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('arm64')) return 'arm64-v8a';
  if (lower.contains('x86_64')) return 'x86_64';
  if (lower.contains('armeabi')) return 'armeabi-v7a';
  return null;
}

UpdatePackage? _parseUpdatePackage(Object? assets) {
  if (assets is! List<dynamic>) return null;
  for (final asset in assets) {
    if (asset is! Map<String, dynamic>) continue;
    final name = asset['name'];
    final size = asset['size'];
    final url = asset['browser_download_url'];
    final digest = asset['digest'];
    if (name is! String || url is! String || digest is! String) continue;
    if (size is! int || size <= 0) continue;
    if (!name.endsWith('.apk')) continue;
    if (!digest.startsWith('sha256:')) continue;
    final sha256 = digest.substring('sha256:'.length).toLowerCase();
    if (!_kSha256Hex.hasMatch(sha256)) continue;
    final variant = _variantForAssetName(name);
    if (variant == null) continue;
    return UpdatePackage(
      name: name,
      downloadUrl: url,
      size: size,
      sha256: sha256,
      platform: 'android',
      variant: variant,
    );
  }
  return null;
}

/// Fetches the latest GitHub release, or returns null on any failure.
Future<ReleaseInfo?> fetchLatestRelease() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client
        .getUrl(Uri.parse(_kReleaseApiUrl))
        .timeout(const Duration(seconds: 8));
    request.headers.set(HttpHeaders.userAgentHeader, 'Kuaiwang-App/4.6.4');
    request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    final response = await request.close().timeout(const Duration(seconds: 8));
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;
    final tag = decoded['tag_name'];
    final url = decoded['html_url'];
    if (tag is! String || tag.isEmpty) return null;
    if (url is! String || url.isEmpty) return null;
    return ReleaseInfo(
      tag: tag,
      url: url,
      package: _parseUpdatePackage(decoded['assets']),
    );
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// True when [latestTag] is a strictly newer dotted numeric version than
/// [current]. A leading `v` is ignored and a `-prerelease` suffix is compared
/// as the same numeric version.
bool isNewerVersion(String latestTag, String current) {
  final latest = _parseVersion(latestTag);
  final now = _parseVersion(current);
  final length = latest.length > now.length ? latest.length : now.length;
  for (var i = 0; i < length; i++) {
    final a = i < latest.length ? latest[i] : 0;
    final b = i < now.length ? now[i] : 0;
    if (a != b) return a > b;
  }
  return false;
}

List<int> _parseVersion(String raw) {
  var text = raw.trim();
  if (text.startsWith('v') || text.startsWith('V')) {
    text = text.substring(1);
  }
  final dash = text.indexOf('-');
  if (dash >= 0) text = text.substring(0, dash);
  return text
      .split('.')
      .map((part) => int.tryParse(part.trim()) ?? 0)
      .toList(growable: false);
}

/// Returns the release when the app must update; null (fail open) when it is
/// up to date, offline, rate-limited or the response is malformed.
Future<ReleaseInfo?> checkForceUpdate() async {
  try {
    final release = await fetchLatestRelease();
    if (release == null) return null;
    return isNewerVersion(release.tag, kAppVersion) ? release : null;
  } on Object {
    return null;
  }
}
