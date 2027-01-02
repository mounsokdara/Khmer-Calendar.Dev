import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';


const urlPattern = r'(?:https?://|\bwww\.)(?:\([^\s()]*\)|[^\s<>()\[\]`"])+(?<![.,;:!?*_\x27])';

final _url = RegExp(urlPattern, caseSensitive: false);
final _openable = RegExp(r'^(https?://|mailto:|www\.)', caseSensitive: false);

Future<void> openExternal(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

mixin LinkSpans<T extends StatefulWidget> on State<T> {
  final _taps = <TapGestureRecognizer>[];

  void clearLinks() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    clearLinks();
    super.dispose();
  }

  TextSpan linkSpan(String label, String url) {
    var target = url.trim();
    if (!_openable.hasMatch(target)) return TextSpan(text: label);
    if (target.toLowerCase().startsWith('www.')) target = 'https://$target';
    final tap = TapGestureRecognizer()..onTap = () => openExternal(target);
    _taps.add(tap);
    final color = Theme.of(context).colorScheme.primary;
    return TextSpan(
      text: label,
      style: TextStyle(color: color, decoration: TextDecoration.underline, decorationColor: color),
      recognizer: tap,
    );
  }

  List<InlineSpan> linkSpans(String text) {
    final out = <InlineSpan>[];
    var at = 0;
    for (final m in _url.allMatches(text)) {
      if (m.start > at) out.add(TextSpan(text: text.substring(at, m.start)));
      out.add(linkSpan(m[0]!, m[0]!));
      at = m.end;
    }
    if (at < text.length) out.add(TextSpan(text: text.substring(at)));
    return out;
  }
}

class LinkText extends StatefulWidget {
  const LinkText(this.data, {super.key, this.style});

  final String data;
  final TextStyle? style;

  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> with LinkSpans {
  @override
  Widget build(BuildContext context) {
    clearLinks();
    return Text.rich(TextSpan(children: linkSpans(widget.data)), style: widget.style);
  }
}
