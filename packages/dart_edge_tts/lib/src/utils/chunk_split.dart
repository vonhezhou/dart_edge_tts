library;

import 'dart:convert';

import 'package:characters/characters.dart';

/// 将文本分割成多个块，每个块的UTF-8编码大小不超过指定的maxBytes值
List<String> ttsSplitText(String text, int maxBytes) {
  if (text.isEmpty || maxBytes <= 0) return [];

  /* ---------- 1. 先把转义实体“保护”起来 ---------- */
  final escapeRegex = RegExp(
    r'&(?:[a-zA-Z][a-zA-Z0-9]*|#(?:x[0-9a-fA-F]+|[0-9]+));',
  );
  final protected = <_Token>[];
  int last = 0;
  for (final m in escapeRegex.allMatches(text)) {
    if (m.start > last) {
      protected.addAll(
        _tokenizeGraphemeClusters(text.substring(last, m.start)),
      );
    }
    protected.add(_Token(m[0]!, true)); // 实体整体
    last = m.end;
  }
  if (last < text.length) {
    protected.addAll(_tokenizeGraphemeClusters(text.substring(last)));
  }

  /* ---------- 2. 贪心装箱 ---------- */
  final chunks = <String>[];
  final sb = StringBuffer();
  int currentBytes = 0;

  for (final token in protected) {
    final tokenBytes = utf8.encode(token.text).length;
    if (currentBytes + tokenBytes > maxBytes) {
      if (sb.isEmpty) {
        // 单个 token 超上限 → 独立成块（或抛异常）
        chunks.add(token.text);
        continue;
      }
      chunks.add(sb.toString());
      sb.clear();
      currentBytes = 0;
      // 重试同一个 token
      if (tokenBytes <= maxBytes) {
        sb.write(token.text);
        currentBytes = tokenBytes;
      } else {
        chunks.add(token.text);
      }
    } else {
      sb.write(token.text);
      currentBytes += tokenBytes;
    }
  }
  if (sb.isNotEmpty) chunks.add(sb.toString());
  return chunks;
}

/* ---------- 3. 把一段普通文本按 grapheme 拆成 token ---------- */
List<_Token> _tokenizeGraphemeClusters(String slice) {
  final out = <_Token>[];
  for (final gc in slice.characters) {
    out.add(_Token(gc, false));
  }
  return out;
}

class _Token {
  final String text;
  final bool isEntity;
  const _Token(this.text, this.isEntity);
}
