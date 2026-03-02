import 'dart:convert';

import 'package:dart_edge_tts/src/utils/chunk_split.dart';
import 'package:test/test.dart';

void main() {
  group('ttsSplitText', () {
    test('grapheme cluster intact — ZWJ emoji', () {
      final chunks = ttsSplitText('👨‍👩‍👧‍👧 family', 25);
      expect(chunks.length, 2);
      expect(chunks[0], '👨‍👩‍👧‍👧');
      expect(chunks[1], ' family');
      expect(utf8.encode(chunks[0]).length, 25); // ZWJ emoji 是 25 B
    });

    test('grapheme cluster — combining accents', () {
      final text = 'e\u{0301} = e\u{0301}'; // e + ́ 两次
      final chunks = ttsSplitText(text, 8);
      expect(chunks, ['é = ', 'é']);
    });

    test('empty text returns empty list', () {
      expect(ttsSplitText('', 100), isEmpty);
    });

    test('maxBytes <= 0 returns empty list', () {
      expect(ttsSplitText('test', 0), isEmpty);
      expect(ttsSplitText('test', -1), isEmpty);
    });

    test('text shorter than maxBytes returns single chunk', () {
      const text = 'Hello, world!';
      final maxBytes = utf8.encode(text).length + 10;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(1));
      expect(result.first, equals(text));
    });

    test('text equal to maxBytes returns single chunk', () {
      const text = 'Hello, world!';
      final maxBytes = utf8.encode(text).length;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(1));
      expect(result.first, equals(text));
    });

    test('text longer than maxBytes splits into multiple chunks', () {
      const text =
          'This is a longer text that should be split into multiple chunks.';
      final maxBytes = 20;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(greaterThan(1)));

      // 验证每个块的UTF-8字节长度不超过maxBytes
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }

      // 验证拼接所有块等于原始文本
      expect(result.join(), equals(text));
    });

    test('handles multi-byte characters correctly', () {
      const text = '你好，世界！这是一个包含多字节字符的文本。';
      final maxBytes = 20;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(greaterThan(1)));

      // 验证每个块的UTF-8字节长度不超过maxBytes
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }

      // 验证拼接所有块等于原始文本
      expect(result.join(), equals(text));
    });

    test('handles HTML escape entities correctly', () {
      const text =
          'Hello &amp; world! This &lt;test&gt; contains &quot;entities&quot;.';
      final maxBytes = 20;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(greaterThan(1)));

      // 验证每个块的UTF-8字节长度不超过maxBytes
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }

      // 验证拼接所有块等于原始文本
      expect(result.join(), equals(text));
    });

    test('single character larger than maxBytes becomes separate chunk', () {
      // 使用一个多字节字符，其UTF-8编码长度大于maxBytes
      const text = '𐍈'; // 这个字符的UTF-8编码是4字节
      const maxBytes = 3; // 小于字符的UTF-8编码长度

      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(1));
      expect(result.first, equals(text));
    });

    test('complex mixed text test', () {
      const text =
          'Hello &amp; 你好！This is a complex text with &lt;entities&gt; and 多字节字符.';
      final maxBytes = 30;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(greaterThan(1)));

      // 验证每个块的UTF-8字节长度不超过maxBytes
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }

      // 验证拼接所有块等于原始文本
      expect(result.join(), equals(text));
    });

    test('edge case: maxBytes is 1', () {
      const text = 'ABC';
      const maxBytes = 1;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(3));
      expect(result, orderedEquals(['A', 'B', 'C']));
    });

    test('edge case: maxBytes is 2', () {
      const text = 'ABC';
      const maxBytes = 2;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(2));
      expect(result[0], equals('AB'));
      expect(result[1], equals('C'));

      // 验证每个块的UTF-8字节长度不超过maxBytes
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }
    });

    test('boundary case: text with only HTML entities', () {
      const text = '&amp;&lt;&gt;&quot;';
      const maxBytes = 10;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(2)); // &amp;&lt; (9字节) 和 &gt;&quot; (10字节)
      expect(result[0], equals('&amp;&lt;'));
      expect(result[1], equals('&gt;&quot;'));
    });

    test('boundary case: mixed single-byte and multi-byte characters', () {
      const text = 'A你B好C';
      const maxBytes = 4; // 刚好能容纳一个中文字符（3字节）+ 一个英文字符（1字节）
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(3));
      expect(result[0], equals('A你'));
      expect(result[1], equals('B好'));
      expect(result[2], equals('C'));

      // 验证每个块的UTF-8字节长度不超过maxBytes
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }
    });

    test('boundary case: very large maxBytes value', () {
      const text = 'This is a relatively short text';
      const maxBytes = 10000;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(1));
      expect(result.first, equals(text));
    });

    test('boundary case: text with Unicode surrogate pairs', () {
      const text = '\u{1F600}\u{1F603}\u{1F604}'; // 😀😃😄
      const maxBytes = 8; // 每个emoji是4字节，所以maxBytes=8应该分成2个块
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(2));
      expect(utf8.encode(result[0]).length, lessThanOrEqualTo(maxBytes));
      expect(utf8.encode(result[1]).length, lessThanOrEqualTo(maxBytes));
    });

    test('boundary case: text with zero-width joiners and complex emojis', () {
      const text = '👨‍👩‍👧‍👧👩‍👩‍👧‍👦👨‍👨‍👧‍👧';
      const maxBytes = 25; // 每个家庭emoji是25字节
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(3));
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }
    });

    test('boundary case: text with numeric HTML entities', () {
      const text = '&#65;&#66;&#67;'; // A B C
      const maxBytes = 8;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(3));
      expect(result, orderedEquals(['&#65;', '&#66;', '&#67;']));
    });

    test('boundary case: text with hexadecimal HTML entities', () {
      const text = '&#x41;&#x42;&#x43;'; // A B C
      const maxBytes = 8;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(3));
      expect(result, orderedEquals(['&#x41;', '&#x42;', '&#x43;']));
    });

    test('boundary case: text starting with HTML entity', () {
      const text = '&amp;Hello World';
      const maxBytes = 10;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(2));
      expect(result[0], equals('&amp;Hello'));
      expect(result[1], equals(' World'));
    });

    test('boundary case: text ending with HTML entity', () {
      const text = 'Hello World&lt;';
      const maxBytes = 10;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(2));
      expect(result[0], equals('Hello Worl'));
      expect(result[1], equals('d&lt;'));
    });

    test('boundary case: consecutive HTML entities', () {
      const text = '&amp;&lt;&gt;&quot;test';
      const maxBytes = 15;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(2));
      expect(result[0], equals('&amp;&lt;&gt;')); // 19字节，超过15，所以只取前两个实体
      expect(result[1], equals('&quot;test'));
    });

    test('boundary case: grapheme clusters with combining characters', () {
      const text = 'cafe\u0301 cafe\u0301'; // café café with combining acute
      const maxBytes = 10;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(greaterThan(1)));

      // 验证每个块的UTF-8字节长度不超过maxBytes
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }

      // 验证拼接所有块等于原始文本
      expect(result.join(), equals(text));
    });

    test('performance test: long text with mixed content', () {
      final text = List.generate(100, (_) => 'Hello &amp; 你好！').join();
      const maxBytes = 50;
      final result = ttsSplitText(text, maxBytes);

      expect(result, hasLength(greaterThan(1)));

      // 验证每个块的UTF-8字节长度不超过maxBytes
      for (final chunk in result) {
        expect(utf8.encode(chunk).length, lessThanOrEqualTo(maxBytes));
      }

      // 验证拼接所有块等于原始文本
      expect(result.join(), equals(text));
    });
  });
}
