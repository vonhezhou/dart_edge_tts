import 'package:dart_edge_tts/src/subtitles/srt_composer.dart';
import 'package:test/test.dart';

void main() {
  test('SRT sorts a copy and uses real line breaks and sequential indices', () {
    final later = SubtitleCue(
      start: const Duration(seconds: 2),
      end: const Duration(milliseconds: 2500),
      content: 'Later',
    );
    final earlier = SubtitleCue(
      start: Duration.zero,
      end: const Duration(seconds: 1),
      content: 'Earlier',
    );
    final cues = [later, earlier];
    expect(
      composeSrt(cues),
      '1\n00:00:00,000 --> 00:00:01,000\nEarlier\n\n'
      '2\n00:00:02,000 --> 00:00:02,500\nLater\n\n',
    );
    expect(cues.first, same(later));
  });

  test('SRT normalizes CRLF and blank lines within subtitle content', () {
    expect(
      composeSrt([
        const SubtitleCue(
          start: Duration.zero,
          end: Duration(seconds: 1),
          content: 'first\r\n\r\nsecond',
        ),
      ]),
      '1\n00:00:00,000 --> 00:00:01,000\nfirst\nsecond\n\n',
    );
  });
}
