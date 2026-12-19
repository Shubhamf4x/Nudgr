import 'package:flutter/material.dart';

class NoteText {
  static const tags = ['b', 'i', 'u', 's', 'code'];
  static final _token = RegExp(
    r'\[(/?)(b|i|u|s|code)\]|&(?:amp|#91);',
    caseSensitive: false,
  );
  final String plain;
  final List<int> marks;
  NoteText(this.plain, this.marks);

  factory NoteText.decode(String source) {
    final out = StringBuffer();
    final marks = <int>[];
    final depth = List.filled(tags.length, 0);
    var mask = 0;
    var start = 0;
    void append(String part) {
      out.write(part);
      marks.addAll(List.filled(part.length, mask));
    }

    for (final token in _token.allMatches(source)) {
      append(source.substring(start, token.start));
      final tag = token.group(2)?.toLowerCase();
      if (tag == null) {
        append(token[0]!.toLowerCase() == '&amp;' ? '&' : '[');
      } else {
        final i = tags.indexOf(tag);
        if (token[1] == '/') {
          if (depth[i] > 0) depth[i]--;
          if (depth[i] == 0) mask &= ~(1 << i);
        } else {
          depth[i]++;
          mask |= 1 << i;
        }
      }
      start = token.end;
    }
    append(source.substring(start));
    return NoteText(out.toString(), marks);
  }

  Iterable<(int, int, int)> get runs sync* {
    for (int i = 0; i < plain.length;) {
      final start = i, mask = marks[i];
      while (i < marks.length && marks[i] == mask) {
        i++;
      }
      yield (start, i, mask);
    }
  }

  String encode() {
    final out = StringBuffer();
    var open = <int>[];
    void change(int mask) {
      final next = [
        for (var i = 0; i < tags.length; i++)
          if (mask & (1 << i) != 0) i,
      ];
      var same = 0;
      while (same < open.length &&
          same < next.length &&
          open[same] == next[same]) {
        same++;
      }
      for (final t in open.skip(same).toList().reversed) {
        out.write('[/${tags[t]}]');
      }
      for (final t in next.skip(same)) {
        out.write('[${tags[t]}]');
      }
      open = next;
    }

    for (final (start, end, mask) in runs) {
      change(mask);
      out.write(
        plain
            .substring(start, end)
            .replaceAllMapped(
              _token,
              (m) => m[0]!.startsWith('[')
                  ? '&#91;${m[0]!.substring(1)}'
                  : '&amp;${m[0]!.substring(1)}',
            ),
      );
    }
    change(0);
    return out.toString();
  }

  TextSpan span(TextStyle base, {TextRange composing = TextRange.empty}) {
    final spans = <TextSpan>[];
    for (final (start, end, mask) in runs) {
      final cuts = [
        start,
        if (composing.start > start && composing.start < end) composing.start,
        if (composing.end > start && composing.end < end) composing.end,
        end,
      ];
      for (int i = 1; i < cuts.length; i++) {
        final from = cuts[i - 1];
        final decorations = [
          if (mask & 4 != 0 || from >= composing.start && from < composing.end)
            TextDecoration.underline,
          if (mask & 8 != 0) TextDecoration.lineThrough,
        ];
        spans.add(
          TextSpan(
            text: plain.substring(from, cuts[i]),
            style: base.copyWith(
              fontWeight: mask & 1 != 0 ? FontWeight.w700 : null,
              fontStyle: mask & 2 != 0 ? FontStyle.italic : null,
              decoration: decorations.isEmpty
                  ? null
                  : TextDecoration.combine(decorations),
              fontFamily: mask & 16 != 0 ? 'monospace' : null,
            ),
          ),
        );
      }
    }
    return TextSpan(style: base, children: spans);
  }
}

class NoteController extends TextEditingController {
  factory NoteController(String saved) =>
      NoteController._(NoteText.decode(saved));
  NoteController._(NoteText note)
    : _marks = note.marks,
      super(text: note.plain);
  final List<int> _marks;
  int? _typing;
  String get encoded => NoteText(text, _marks).encode();

  int _at(int index) => index < 0 || index >= _marks.length ? 0 : _marks[index];
  int _insertion(int index) => _typing ?? (_at(index - 1) & _at(index));

  @override
  set value(TextEditingValue next) {
    final old = value;
    if (old.text != next.text) {
      final a = old.text, b = next.text;
      var start = 0;
      final bound = next.selection.isValid ? next.selection.end : b.length;
      final oldSelection = old.selection;
      final limit =
          oldSelection.isValid &&
              !oldSelection.isCollapsed &&
              b.startsWith(a.substring(0, oldSelection.start)) &&
              b.endsWith(a.substring(oldSelection.end))
          ? oldSelection.start.clamp(0, bound)
          : bound;
      while (start < a.length &&
          start < limit &&
          a.codeUnitAt(start) == b.codeUnitAt(start)) {
        start++;
      }
      var left = a.length, right = b.length;
      while (left > start &&
          right > start &&
          a.codeUnitAt(left - 1) == b.codeUnitAt(right - 1)) {
        left--;
        right--;
      }
      final mask = left > start ? _at(start) : _insertion(start);
      _marks.replaceRange(start, left, List.filled(right - start, mask));
      if (b.isEmpty || left > start) _typing = null;
    } else if (next.selection != old.selection) {
      _typing = null;
    }
    super.value = next;
  }

  bool active(String tag) {
    final bit = 1 << NoteText.tags.indexOf(tag);
    final range = selection;
    if (!range.isValid || range.isCollapsed) {
      return _insertion(range.isValid ? range.start : text.length) & bit != 0;
    }
    return _marks.getRange(range.start, range.end).every((m) => m & bit != 0);
  }

  void toggle(String tag) {
    if (!selection.isValid) {
      selection = TextSelection.collapsed(offset: text.length);
    }
    final bit = 1 << NoteText.tags.indexOf(tag);
    if (selection.isCollapsed) {
      _typing = _insertion(selection.start) ^ bit;
    } else {
      final remove = active(tag);
      for (var i = selection.start; i < selection.end; i++) {
        _marks[i] = remove ? _marks[i] & ~bit : _marks[i] | bit;
      }
    }
    notifyListeners();
  }

  void list(bool numbered) {
    final range = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    final first = text.substring(0, range.start).lastIndexOf('\n') + 1;
    final starts = [
      first,
      for (int i = first; i < range.end - 1; i++)
        if (text[i] == '\n') i + 1,
    ];
    final prefix = RegExp(r'^(?:- |\d+\. )');
    final matches = starts
        .map((i) => prefix.firstMatch(text.substring(i))?[0] ?? '')
        .toList();
    final remove = matches.every(
      (s) => numbered ? s.isNotEmpty && s != '- ' : s == '- ',
    );
    var updated = text;
    int end = range.end;
    for (int i = starts.length - 1; i >= 0; i--) {
      final start = starts[i], old = matches[i];
      final added = remove
          ? ''
          : numbered
          ? '${i + 1}. '
          : '- ';
      updated = updated.replaceRange(start, start + old.length, added);
      _marks.replaceRange(
        start,
        start + old.length,
        List.filled(added.length, 0),
      );
      end += added.length - old.length;
    }
    _typing = null;
    super.value = TextEditingValue(
      text: updated,
      selection: TextSelection(
        baseOffset: range.isCollapsed
            ? end.clamp(first, updated.length)
            : first,
        extentOffset: end.clamp(first, updated.length),
      ),
    );
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    required bool withComposing,
    TextStyle? style,
  }) => NoteText(text, _marks).span(
    style ?? const TextStyle(),
    composing: withComposing ? value.composing : TextRange.empty,
  );
}
