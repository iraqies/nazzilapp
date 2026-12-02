import 'package:flutter_test/flutter_test.dart';
import 'package:nazzil/data/clients/facebook_client.dart';

void main() {
  test('reads HD and SD from progressive_urls entries', () {
    const html = r'''
      <script type="application/json">{"videoDeliveryResponseResult":{"progressive_urls":[
        {"progressive_url":"https:\/\/video.fbcdn.net\/sd.mp4?a=1&b=2","failure_reason":null,"metadata":{"quality":"SD"}},
        {"progressive_url":"https:\/\/video.fbcdn.net\/hd.mp4?a=1&b=2","failure_reason":null,"metadata":{"quality":"HD"}}
      ]}}</script>
      <meta property="og:title" content="My clip | Facebook">
      <meta property="og:image" content="https://scontent.example/thumb.jpg">
    ''';
    final video = FacebookClient.parseVideoPage(html);
    expect(video.hd, 'https://video.fbcdn.net/hd.mp4?a=1&b=2');
    expect(video.sd, 'https://video.fbcdn.net/sd.mp4?a=1&b=2');
    expect(video.title, 'My clip');
    expect(video.thumbnail, 'https://scontent.example/thumb.jpg');
  });

  test('reads legacy keys and skips null values', () {
    const html = r'''
      {"browser_native_hd_url":null,"playable_url_quality_hd":"https:\/\/v.fbcdn.net\/hd.mp4?x=1%2Fy",
       "browser_native_sd_url":"https:\/\/v.fbcdn.net\/sd.mp4","playable_url":"https:\/\/v.fbcdn.net\/other.mp4"}
    ''';
    final video = FacebookClient.parseVideoPage(html);
    expect(video.hd, 'https://v.fbcdn.net/hd.mp4?x=1%2Fy');
    expect(video.sd, 'https://v.fbcdn.net/sd.mp4');
  });

  test('playable_url_quality_hd is not mistaken for playable_url', () {
    const html = r'{"playable_url_quality_hd":"https://v.fbcdn.net/hd.mp4"}';
    final video = FacebookClient.parseVideoPage(html);
    expect(video.hd, 'https://v.fbcdn.net/hd.mp4');
    expect(video.sd, isNull);
  });

  test('crawler pages give og:video as the only link', () {
    const html = '''
      <meta property="og:video:secure_url" content="https://v.fbcdn.net/one.mp4?a=1&amp;b=2">
      <meta property="og:image" content="https://scontent.example/t.jpg">
    ''';
    final video = FacebookClient.parseVideoPage(html);
    expect(video.hd, isNull);
    expect(video.sd, 'https://v.fbcdn.net/one.mp4?a=1&b=2');
  });

  test('image links are never returned as video', () {
    const html = r'{"playable_url":"https://scontent.example/pic.jpg"}';
    expect(FacebookClient.parseVideoPage(html).isEmpty, isTrue);
  });

  test('page without video data is empty', () {
    expect(FacebookClient.parseVideoPage('<html>Log in</html>').isEmpty, isTrue);
  });
}
