import '../../models/media.dart';
import '../link_parser.dart';
import '../net.dart';

/// Video links and details read from one Facebook page.
class FbVideo {
  const FbVideo({this.hd, this.sd, this.title, this.thumbnail});

  final String? hd;
  final String? sd;
  final String? title;
  final String? thumbnail;

  bool get isEmpty => hd == null && sd == null;
}

class _Attempt {
  const _Attempt(this.url, this.userAgent);
  final String url;
  final String userAgent;
}

class FacebookClient {
  FacebookClient(this.net);
  final NetClient net;

  Future<MediaInfo> fetch(String pageUrl) async {
    final resolved = await LinkParser.resolve(pageUrl);
    Object? last;
    for (final attempt in _attempts(resolved)) {
      try {
        final html = await net.get(
          attempt.url,
          headers: {'Referer': 'https://www.facebook.com/'},
          userAgent: attempt.userAgent,
        );
        final video = parseVideoPage(html);
        if (video.isEmpty) continue;
        return _info(resolved, video);
      } catch (error) {
        last = error;
      }
    }
    throw last ??
        StateError('Could not read this Facebook video. It may be private.');
  }

  /// Pages to try, in order. Facebook serves the video data in different
  /// places depending on the page and on who is asking:
  ///  * the normal watch page carries it in the page's embedded JSON,
  ///  * reels are reachable through the `watch/?v=<id>&_rdr` redirect,
  ///  * the plugin player page is lighter and often still has the links,
  ///  * the link-preview crawler is given plain `og:video` tags.
  List<_Attempt> _attempts(String resolved) {
    final www = resolved
        .replaceAll('://m.facebook.com/', '://www.facebook.com/')
        .replaceAll('://web.facebook.com/', '://www.facebook.com/');
    final idMatch = RegExp(r'(?:videos|reels?)/(\d+)|[?&]v=(\d+)').firstMatch(www);
    final id = idMatch?.group(1) ?? idMatch?.group(2);
    final mobile = www.replaceAll('://www.facebook.com/', '://m.facebook.com/');
    final basic = www.replaceAll('://www.facebook.com/', '://mbasic.facebook.com/');
    final plugin =
        'https://www.facebook.com/plugins/video.php?href=${Uri.encodeQueryComponent(www)}';
    final seen = <String>{};
    final out = <_Attempt>[];
    void add(String? url, String ua) {
      if (url == null || url.isEmpty) return;
      if (seen.add('$ua|$url')) out.add(_Attempt(url, ua));
    }

    add(www, NetHints.desktopUa);
    if (id != null) add('https://m.facebook.com/watch/?v=$id&_rdr', NetHints.desktopUa);
    add(mobile, NetHints.desktopUa);
    add(plugin, NetHints.desktopUa);
    add(www, NetHints.facebookUa);
    add(basic, NetHints.mobileUa);
    return out;
  }

  /// Reads the video links out of a Facebook page. Pure function, so it can
  /// be tested without a network.
  static FbVideo parseVideoPage(String html) {
    final hd = <String>[];
    final sd = <String>[];

    String? decode(String? raw) {
      if (raw == null) return null;
      final value = raw
          .replaceAllMapped(
            RegExp(r'\\u([0-9a-fA-F]{4})'),
            (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
          )
          .replaceAll(r'\/', '/')
          .replaceAll('&amp;', '&')
          .trim();
      if (!value.startsWith('http')) return null;
      final lower = value.toLowerCase();
      for (final image in const ['.jpg', '.jpeg', '.png', '.webp', '.gif']) {
        if (lower.contains(image)) return null;
      }
      return value;
    }

    void collect(List<String> into, String key) {
      final pattern = RegExp('"$key"\\s*:\\s*"([^"]+)"');
      for (final m in pattern.allMatches(html)) {
        final url = decode(m.group(1));
        if (url != null && !into.contains(url)) into.add(url);
      }
    }

    // Newer pages: { "progressive_url": "...", "metadata": { "quality": "HD" } }
    final progressive = RegExp(
      r'"progressive_url"\s*:\s*"([^"]+)"[^{}]*\{[^{}]*"quality"\s*:\s*"(HD|SD)"',
    );
    for (final m in progressive.allMatches(html)) {
      final url = decode(m.group(1));
      if (url == null) continue;
      final list = m.group(2) == 'HD' ? hd : sd;
      if (!list.contains(url)) list.add(url);
    }

    // Older and alternative keys. The "no ratelimit" links come first because
    // Facebook does not throttle them.
    for (final key in const [
      'browser_native_hd_url',
      'playable_url_quality_hd',
      'hd_src_no_ratelimit',
      'hd_src',
    ]) {
      collect(hd, key);
    }
    for (final key in const [
      'browser_native_sd_url',
      'playable_url',
      'sd_src_no_ratelimit',
      'sd_src',
    ]) {
      collect(sd, key);
    }

    // Plain meta tags, which the link-preview crawler is given.
    final meta = [og(html, 'video:secure_url'), og(html, 'video')]
        .map(decode)
        .whereType<String>();
    for (final url in meta) {
      if (!sd.contains(url) && !hd.contains(url)) sd.add(url);
    }

    var title = og(html, 'title');
    if (title != null) {
      title = title.replaceFirst(RegExp(r'\s*\|\s*Facebook\s*$'), '').trim();
      if (title.isEmpty) title = null;
    }
    return FbVideo(
      hd: hd.isEmpty ? null : hd.first,
      sd: sd.isEmpty ? null : sd.first,
      title: title,
      thumbnail: og(html, 'image'),
    );
  }

  MediaInfo _info(String resolved, FbVideo video) {
    final best = video.hd ?? video.sd!;
    final normal = video.sd ?? best;
    return MediaInfo(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: video.title ?? 'Facebook video',
      thumbnail: video.thumbnail,
      webpageUrl: resolved,
      platform: PlatformId.facebook,
      options: [
        QualityOption(
          id: 'fb-hd',
          label: 'HD',
          ext: 'mp4',
          kind: MediaKind.video,
          directUrl: best,
        ),
        if (normal != best)
          QualityOption(
            id: 'fb-sd',
            label: 'SD',
            ext: 'mp4',
            kind: MediaKind.video,
            directUrl: normal,
          ),
        QualityOption(
          id: 'fb-audio',
          label: 'Audio',
          ext: 'm4a',
          kind: MediaKind.audio,
          directUrl: best,
        ),
      ],
    );
  }
}
