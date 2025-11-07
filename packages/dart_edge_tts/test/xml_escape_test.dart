import 'package:dart_edge_tts/src/utils/xml_escape.dart';
import 'package:test/test.dart';

void main() {
  group('XmlEscape.escape', () {
    test('basic XML characters are escaped', () {
      const raw = 'Hello & World <test> content';
      const expected = 'Hello &amp; World &lt;test&gt; content';
      expect(XmlEscape.escape(raw), equals(expected));
    });

    test('ampersand is escaped first to prevent double escaping', () {
      const raw = '&amp; &lt; &gt;';
      const expected = '&amp;amp; &amp;lt; &amp;gt;';
      expect(XmlEscape.escape(raw), equals(expected));
    });

    test('empty string returns empty string', () {
      expect(XmlEscape.escape(''), equals(''));
    });

    test('text without special characters remains unchanged', () {
      const raw = 'Hello World';
      expect(XmlEscape.escape(raw), equals(raw));
    });

    test('text with only ampersand', () {
      const raw = '&';
      const expected = '&amp;';
      expect(XmlEscape.escape(raw), equals(expected));
    });

    test('text with only less than', () {
      const raw = '<';
      const expected = '&lt;';
      expect(XmlEscape.escape(raw), equals(expected));
    });

    test('text with only greater than', () {
      const raw = '>';
      const expected = '&gt;';
      expect(XmlEscape.escape(raw), equals(expected));
    });

    test('complex text with mixed characters', () {
      const raw = 'Test & <xml> content > more & text';
      const expected = 'Test &amp; &lt;xml&gt; content &gt; more &amp; text';
      expect(XmlEscape.escape(raw), equals(expected));
    });

    test('text with quotes when isAttribute is false', () {
      const raw = '"test" \'quote\'';
      expect(XmlEscape.escape(raw), equals(raw));
    });

    test('text with quotes when isAttribute is true', () {
      const raw = '"test" \'quote\'';
      const expected = '&quot;test&quot; &apos;quote&apos;';
      expect(XmlEscape.escape(raw, isAttribute: true), equals(expected));
    });

    test('mixed content with attribute escaping', () {
      const raw = 'Hello & "World" <test> \'content\'';
      const expected =
          'Hello &amp; &quot;World&quot; &lt;test&gt; &apos;content&apos;';
      expect(XmlEscape.escape(raw, isAttribute: true), equals(expected));
    });
  });

  group('XmlEscape.unescape', () {
    test('basic XML entities are unescaped', () {
      const escaped = 'Hello &amp; World &lt;test&gt; content';
      const expected = 'Hello & World <test> content';
      expect(XmlEscape.unescape(escaped), equals(expected));
    });

    test('quotes and apostrophes are unescaped', () {
      const escaped = '&quot;test&quot; &apos;quote&apos;';
      const expected = '"test" \'quote\'';
      expect(XmlEscape.unescape(escaped), equals(expected));
    });

    test('empty string returns empty string', () {
      expect(XmlEscape.unescape(''), equals(''));
    });

    test('text without entities remains unchanged', () {
      const escaped = 'Hello World';
      expect(XmlEscape.unescape(escaped), equals(escaped));
    });

    test('decimal character entities are unescaped', () {
      const escaped = 'A&#65; B&#66; C&#67;';
      const expected = 'AA BB CC';
      expect(XmlEscape.unescape(escaped), equals(expected));
    });

    test('hexadecimal character entities are unescaped', () {
      const escaped = 'A&#x41; B&#x42; C&#x43;';
      const expected = 'AA BB CC';
      expect(XmlEscape.unescape(escaped), equals(expected));
    });

    test('mixed entities are unescaped correctly', () {
      const escaped = '&lt;&#65;&gt; &amp;&#x42;&quot;';
      const expected = '<A> &B"';
      expect(XmlEscape.unescape(escaped), equals(expected));
    });

    test('complex text with all entity types', () {
      const escaped =
          '&lt;test &amp; value=&quot;hello&quot; &apos;world&apos;&gt; &#65;&#x42;';
      const expected = '<test & value="hello" \'world\'> AB';
      expect(XmlEscape.unescape(escaped), equals(expected));
    });

    test('invalid decimal entity is left as-is', () {
      const escaped = '&#invalid;';
      expect(XmlEscape.unescape(escaped), equals(escaped));
    });

    test('invalid hexadecimal entity is left as-is', () {
      const escaped = '&#xinvalid;';
      expect(XmlEscape.unescape(escaped), equals(escaped));
    });

    test('partial entity at end of string is left as-is', () {
      const escaped = 'test &amp';
      expect(XmlEscape.unescape(escaped), equals(escaped));
    });

    test('unknown entity is left as-is', () {
      const escaped = '&unknown;';
      expect(XmlEscape.unescape(escaped), equals(escaped));
    });
  });

  group('XmlEscape round-trip tests', () {
    test('escape then unescape returns original text', () {
      const original = 'Hello & World <test> "content" \'quote\'';
      final escaped = XmlEscape.escape(original, isAttribute: true);
      final unescaped = XmlEscape.unescape(escaped);
      expect(unescaped, equals(original));
    });

    test('unescape then escape returns escaped text', () {
      const escaped =
          'Hello &amp; World &lt;test&gt; &quot;content&quot; &apos;quote&apos;';
      final unescaped = XmlEscape.unescape(escaped);
      final reescaped = XmlEscape.escape(unescaped, isAttribute: true);
      expect(reescaped, equals(escaped));
    });

    test('round-trip with numeric entities', () {
      const original = 'A B C';
      final escaped = XmlEscape.escape(original);
      final unescaped = XmlEscape.unescape(escaped);
      expect(unescaped, equals(original));
    });
  });

  group('XmlEscape edge cases', () {
    test('text with only spaces', () {
      const raw = '   ';
      expect(XmlEscape.escape(raw), equals(raw));
      expect(XmlEscape.unescape(raw), equals(raw));
    });

    test('text with newlines and tabs', () {
      const raw = 'Hello\nWorld\tTest';
      expect(XmlEscape.escape(raw), equals(raw));
      expect(XmlEscape.unescape(raw), equals(raw));
    });

    test('Unicode characters', () {
      const raw = '你好，世界！🎉';
      expect(XmlEscape.escape(raw), equals(raw));
      expect(XmlEscape.unescape(raw), equals(raw));
    });

    test('text with mixed Unicode and XML characters', () {
      const raw = '你好 & 世界 <test> 🎉';
      const expected = '你好 &amp; 世界 &lt;test&gt; 🎉';
      expect(XmlEscape.escape(raw), equals(expected));
    });

    test('very long text', () {
      final raw = '${'A' * 1000}&${'B' * 1000}';
      final escaped = XmlEscape.escape(raw);
      final unescaped = XmlEscape.unescape(escaped);
      expect(unescaped, equals(raw));
    });
  });
}
