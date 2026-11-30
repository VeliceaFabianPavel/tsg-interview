/// Validation of links that come from outside the app.
///
/// Story links and links inside comments are written by strangers. Before
/// one is shown as tappable or handed to the operating system it has to
/// pass [SafeUrl.parse]: only `http` and `https`, a real host, no embedded
/// credentials and a sane length. Everything else (`javascript:`, `file:`,
/// `intent:`, custom app schemes, `data:` ...) is refused, so a link can
/// never run code, open a local file or trigger another app.
abstract final class SafeUrl {
  static const maxLength = 2048;
  static const _allowedSchemes = {'http', 'https'};

  /// Returns the parsed URL when it is safe to open, otherwise `null`.
  static Uri? parse(String? raw) {
    if (raw == null) return null;
    final text = raw.trim();
    if (text.isEmpty || text.length > maxLength) return null;
    // Control characters and whitespace are never valid in a URL; they are a
    // classic way of smuggling a different scheme past naive checks.
    if (RegExp(r'[\x00-\x20\x7F]').hasMatch(text)) return null;

    final uri = Uri.tryParse(text);
    if (uri == null) return null;
    if (!_allowedSchemes.contains(uri.scheme.toLowerCase())) return null;
    if (uri.host.isEmpty) return null;
    if (uri.userInfo.isNotEmpty) return null;
    return uri;
  }

  /// The address of a story's discussion on Hacker News. Built from the
  /// numeric id only, so it cannot be tampered with.
  static Uri hackerNewsItem(int id) => Uri.https('news.ycombinator.com', '/item', {'id': '$id'});

  /// A short, readable host for display: `www.example.com` → `example.com`.
  static String? displayHost(Uri? uri) {
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    return host.startsWith('www.') ? host.substring(4) : host;
  }
}
