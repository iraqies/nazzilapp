import '../../models/media.dart';
import '../link_parser.dart';
import '../net.dart';

/// Links read from an fdown.net result page.
class FdownResult {
  const FdownResult({this.hd, this.sd, this.title, this.thumbnail});

  final String? hd;
  final String? sd;
  final String? title;
  final String? thumbnail;

  bool get isEmpty => hd == null && sd == null;
}

class FacebookClient {
  FacebookClient(this.net);
  final NetClient net;

  static const _fdownEndpoint = 'https://fdown.net/download.php';

  Future<MediaInfo> fetch(String pageUrl) async {
    final resolved = await LinkParser.resolve(pageUrl);
    Object? last;
    try {
      return await _fetchDirect(resolved);
    } catch (error) {
      last = error;
    }
    // Facebook changes its page markup often, so when reading the page
    // ourselves fails we ask fdown.net, which resolves the same links.
    try {
      return await _fetchFdown(resolved);
    } catch (_) {
      throw last;
    }
  }

  Future<MediaInfo> _fetchDirect(String resolved) async {
    final encoded = Uri.encodeQueryComponent(resolved);
    final pages = uniqueUrls([
      resolved,
      resolved.replaceAll('www.facebook.com', 'm.facebook.com'),
      'https://www.facebook.com/plugins/video.php?href=$encoded',
    ]);
    Object? last;
    for (final page in pages) {
      try {
        final html = await net.get(
          page,
          headers: {'Referer': 'https://www.facebook.com/'},
          userAgent: NetHints.desktopUa,
        );
        final urls = uniqueUrls([
          firstGroup(html, [RegExp(r'"browser_native_hd_url"\s*:\s*"([^"]+)"')]),
          firstGroup(html, [RegExp(r'"playable_url_quality_hd"\s*:\s*"([^"]+)"')]),
          firstGroup(html, [RegExp(r'"hd_src"\s*:\s*"([^"]+)"')]),
          firstGroup(html, [RegExp(r'"browser_native_sd_url"\s*:\s*"([^"]+)"')]),
          firstGroup(html, [RegExp(r'"playable_url"\s*:\s*"([^"]+)"')]),
          firstGroup(html, [RegExp(r'"sd_src"\s*:\s*"([^"]+)"')]),
          og(html, 'video:secure_url'),
          og(html, 'video'),
        ]);
        if (urls.isEmpty) continue;
        return _info(
          resolved,
          title: og(html, 'title'),
          thumbnail: og(html, 'image'),
          hd: urls.first,
          sd: urls.last,
        );
      } catch (error) {
        last = error;
      }
    }
    throw last ?? StateError('Could not load this Facebook link');
  }

  Future<MediaInfo> _fetchFdown(String resolved) async {
    final html = await net.post(
      _fdownEndpoint,
      'URLz=${Uri.encodeQueryComponent(resolved)}',
      headers: {
        'Referer': 'https://fdown.net/',
        'Origin': 'https://fdown.net',
        'Accept': 'text/html,application/xhtml+xml',
      },
      userAgent: NetHints.desktopUa,
    );
    final result = parseFdown(html);
    if (result.isEmpty) {
      throw StateError('Could not load this Facebook link');
    }
    final hd = result.hd ?? result.sd!;
    final sd = result.sd ?? hd;
    return _info(
      resolved,
      title: result.title,
      thumbnail: result.thumbnail,
      hd: hd,
      sd: sd,
    );
  }

  /// Reads the HD and normal-quality links from an fdown.net result page.
  /// Pure function so it can be tested without a network.
  static FdownResult parseFdown(String html) {
    String? anchor(String id) => firstGroup(html, [
          RegExp('<a[^>]*\\bid=["\']$id["\'][^>]*\\bhref=["\']([^"\']+)', caseSensitive: false),
          RegExp('<a[^>]*\\bhref=["\']([^"\']+)["\'][^>]*\\bid=["\']$id["\']', caseSensitive: false),
        ]);

    String? labelled(String label) => firstGroup(html, [
          RegExp('<a[^>]*\\bhref=["\']([^"\']+)["\'][^>]*>\\s*$label', caseSensitive: false),
        ]);

    String? valid(String? url) {
      if (url == null) return null;
      final clean = url.trim();
      return clean.startsWith('http') ? clean : null;
    }

    final hd = valid(anchor('hdlink')) ?? valid(labelled('Download Video in HD'));
    final sd = valid(anchor('sdlink')) ?? valid(labelled('Download Video in Normal'));
    return FdownResult(
      hd: hd,
      sd: sd,
      title: og(html, 'title'),
      thumbnail: valid(
        firstGroup(html, [
          RegExp('class=["\']lib-img-show["\'][^>]*\\bsrc=["\']([^"\']+)', caseSensitive: false),
          RegExp('\\bsrc=["\']([^"\']+)["\'][^>]*class=["\']lib-img-show["\']', caseSensitive: false),
        ]),
      ),
    );
  }

  MediaInfo _info(
    String resolved, {
    String? title,
    String? thumbnail,
    required String hd,
    required String sd,
  }) {
    return MediaInfo(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: title ?? 'Facebook video',
      thumbnail: thumbnail,
      webpageUrl: resolved,
      platform: PlatformId.facebook,
      options: [
        QualityOption(
          id: 'fb-hd',
          label: 'HD',
          ext: 'mp4',
          kind: MediaKind.video,
          directUrl: hd,
        ),
        if (sd != hd)
          QualityOption(
            id: 'fb-sd',
            label: 'SD',
            ext: 'mp4',
            kind: MediaKind.video,
            directUrl: sd,
          ),
        QualityOption(
          id: 'fb-audio',
          label: 'Audio',
          ext: 'm4a',
          kind: MediaKind.audio,
          directUrl: hd,
        ),
      ],
    );
  }
}
