import 'package:flutter_test/flutter_test.dart';
import 'package:nazzil/data/clients/facebook_client.dart';

void main() {
  test('reads HD and SD links from an fdown result page', () {
    const html = '''
      <meta property="og:title" content="My clip">
      <img class="lib-img-show" src="https://scontent.example/thumb.jpg">
      <a id="sdlink" href="https://video.fbcdn.net/sd.mp4?a=1&amp;b=2" download>Download Video in Normal Quality</a>
      <a href="https://video.fbcdn.net/hd.mp4?a=1&amp;b=2" id="hdlink" download>Download Video in HD Quality</a>
    ''';
    final result = FacebookClient.parseFdown(html);
    expect(result.hd, 'https://video.fbcdn.net/hd.mp4?a=1&b=2');
    expect(result.sd, 'https://video.fbcdn.net/sd.mp4?a=1&b=2');
    expect(result.title, 'My clip');
    expect(result.thumbnail, 'https://scontent.example/thumb.jpg');
  });

  test('falls back to link text when ids are missing', () {
    const html = '''
      <a href="https://v.example/hd.mp4">Download Video in HD Quality</a>
      <a href="https://v.example/sd.mp4">Download Video in Normal Quality</a>
    ''';
    final result = FacebookClient.parseFdown(html);
    expect(result.hd, 'https://v.example/hd.mp4');
    expect(result.sd, 'https://v.example/sd.mp4');
  });

  test('result page without links is empty', () {
    expect(FacebookClient.parseFdown('<html>No video found</html>').isEmpty, isTrue);
  });
}
