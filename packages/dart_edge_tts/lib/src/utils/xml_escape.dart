/// SSML 专用的 XML escape / unescape 工具
abstract class XmlEscape {
  /// 把原始文本转成可安全塞进 `<voice>/<prosody>` 等节点的字符串
  /// 若后续要放进属性，请把 [isAttribute] 置为 true
  static String escape(String raw, {bool isAttribute = false}) {
    final escaped = raw
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');

    if (isAttribute) {
      return escaped
          .replaceAllMapped(RegExp(r'["]'), (m) => '&quot;')
          .replaceAllMapped(RegExp(r"[']"), (m) => '&apos;');
    }

    return escaped;
  }

  /// 反转义：支持 &amp; &lt; &gt; &quot; &apos; 以及 &#nnn; &#xHH;
  static String unescape(String escaped) {
    return escaped
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
          final c = int.parse(m.group(1)!);
          return String.fromCharCode(c);
        })
        .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
          final c = int.parse(m.group(1)!, radix: 16);
          return String.fromCharCode(c);
        });
  }
}
