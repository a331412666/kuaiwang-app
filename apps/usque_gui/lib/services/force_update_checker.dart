import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Version compiled into the app; the build script passes `--dart-define`.
const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '4.5.0',
);

const String _kReleaseApiUrl =
    'https://api.github.com/repos/a331412666/kuaiwang-app/releases/latest';

class ReleaseInfo {
  const ReleaseInfo({required this.tag, required this.url});

  final String tag;
  final String url;
}

/// Fetches the latest GitHub release, or returns null on any failure.
Future<ReleaseInfo?> fetchLatestRelease() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client
        .getUrl(Uri.parse(_kReleaseApiUrl))
        .timeout(const Duration(seconds: 8));
    request.headers.set(HttpHeaders.userAgentHeader, 'Kuaiwang-App/4.5.0');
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
    return ReleaseInfo(tag: tag, url: url);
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
