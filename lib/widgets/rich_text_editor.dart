import 'package:material_ui/material_ui.dart';

/// Lightweight rich-text editor for the HTML `description` fields used by the
/// web admin. It edits the stored HTML directly (toolbar wraps the selection
/// in semantic tags) and renders a live preview of the same HTML.
class RichTextEditor extends StatefulWidget {
  const RichTextEditor({
    super.key,
    required this.html,
    required this.onChanged,
    this.label = 'Description',
    this.hint = 'Write the product description…',
    this.required = false,
    this.minLines = 6,
    this.maxLines = 14,
  });

  final String html;
  final ValueChanged<String> onChanged;
  final String label;
  final String hint;
  final bool required;
  final int minLines;
  final int maxLines;

  @override
  State<RichTextEditor> createState() => _RichTextEditorState();
}

class _RichTextEditorState extends State<RichTextEditor> {
  late final TextEditingController _controller;
  bool _preview = false;
  String _lastValue = '';

  @override
  void initState() {
    super.initState();
    _lastValue = widget.html;
    _controller = TextEditingController(text: widget.html);
  }

  @override
  void didUpdateWidget(covariant RichTextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.html != _lastValue && widget.html != _controller.text) {
      _lastValue = widget.html;
      _controller.value = TextEditingValue(
        text: widget.html,
        selection: const TextSelection.collapsed(offset: 0),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _emit(String value, int caret) {
    _lastValue = value;
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: caret),
    );
    widget.onChanged(value);
    setState(() {});
  }

  String get _selectedText {
    final selection = _controller.selection;
    if (!selection.isValid || selection.isCollapsed) return '';
    return _controller.text.substring(selection.start, selection.end);
  }

  int get _selectionStart =>
      _controller.selection.isValid ? _controller.selection.start : 0;

  int get _selectionEnd => _controller.selection.isValid
      ? _controller.selection.end
      : _selectionStart;

  void _applyAround(String value, int caret) {
    _emit(value, caret.clamp(0, value.length));
  }

  void _wrapInline(String open, String close) {
    final text = _controller.text;
    final start = _selectionStart;
    final end = _selectionEnd;
    final selected = _selectedText;
    final replacement = '$open$selected$close';
    final next = text.replaceRange(start, end, replacement);
    _applyAround(
      next,
      selected.isEmpty ? start + open.length : start + replacement.length,
    );
  }

  void _wrapBlock(String tag) {
    final text = _controller.text;
    final start = _selectionStart;
    final end = _selectionEnd;
    final selected = _selectedText.trim();
    final replacement = '<$tag>$selected</$tag>';
    final needsLeadingBreak = start > 0 && !text[start - 1].contains('\n');
    final needsTrailingBreak = end < text.length && !text[end].contains('\n');
    final block =
        '${needsLeadingBreak ? '\n' : ''}$replacement${needsTrailingBreak ? '\n' : ''}';
    final next = text.replaceRange(start, end, block);
    _applyAround(next, start + block.length);
  }

  void _list(bool ordered) {
    final text = _controller.text;
    final start = _selectionStart;
    final end = _selectionEnd;
    final selected = _selectedText.trim();
    final tag = ordered ? 'ol' : 'ul';
    final lines = selected.isEmpty
        ? ['Item']
        : selected
              .split('\n')
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .toList();
    final replacement =
        '<$tag>${lines.map((line) => '<li>$line</li>').join()}</$tag>';
    final needsBreak = start > 0 && !text[start - 1].contains('\n');
    final block = '${needsBreak ? '\n' : ''}$replacement';
    final next = text.replaceRange(start, end, block);
    _applyAround(next, start + block.length);
  }

  Future<void> _insertLink() async {
    final controller = TextEditingController(
      text: _selectedText.contains('<') ? '' : _selectedText,
    );
    final url = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Insert link'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Link URL',
            hintText: 'https://…',
          ),
          onSubmitted: (text) => Navigator.of(dialogContext).pop(text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Insert'),
          ),
        ],
      ),
    );
    controller.dispose();
    final href = url?.trim() ?? '';
    if (href.isEmpty || !mounted) return;
    final text = _controller.text;
    final start = _selectionStart;
    final end = _selectionEnd;
    final label = _selectedText.isEmpty ? href : _selectedText;
    final replacement = '<a href="$href">$label</a>';
    final next = text.replaceRange(start, end, replacement);
    _applyAround(next, start + replacement.length);
  }

  void _clearFormatting() {
    final text = _controller.text;
    final start = _selectionStart;
    final end = _selectionEnd;
    if (_selectedText.isEmpty) return;
    final plain = _selectedText.replaceAll(RegExp(r'<[^>]+>'), '');
    final next = text.replaceRange(start, end, plain);
    _applyAround(next, start + plain.length);
  }

  void _insert(String snippet) {
    final text = _controller.text;
    final start = _selectionStart;
    final end = _selectionEnd;
    final next = text.replaceRange(start, end, snippet);
    _applyAround(next, start + snippet.length);
  }

  Widget _toolbarButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    bool active = false,
  }) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      style: active
          ? IconButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            )
          : null,
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
    );
  }

  Widget _toolbar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _toolbarButton(
            icon: Icons.format_bold_rounded,
            tooltip: 'Bold',
            onPressed: () => _wrapInline('<strong>', '</strong>'),
          ),
          _toolbarButton(
            icon: Icons.format_italic_rounded,
            tooltip: 'Italic',
            onPressed: () => _wrapInline('<em>', '</em>'),
          ),
          _toolbarButton(
            icon: Icons.format_underline_rounded,
            tooltip: 'Underline',
            onPressed: () => _wrapInline('<u>', '</u>'),
          ),
          _toolbarButton(
            icon: Icons.format_strikethrough_rounded,
            tooltip: 'Strikethrough',
            onPressed: () => _wrapInline('<s>', '</s>'),
          ),
          const VerticalDivider(width: 12),
          _toolbarButton(
            icon: Icons.title_rounded,
            tooltip: 'Heading',
            onPressed: () => _wrapBlock('h2'),
          ),
          _toolbarButton(
            icon: Icons.subject_rounded,
            tooltip: 'Paragraph',
            onPressed: () => _wrapBlock('p'),
          ),
          _toolbarButton(
            icon: Icons.format_list_bulleted_rounded,
            tooltip: 'Bullet list',
            onPressed: () => _list(false),
          ),
          _toolbarButton(
            icon: Icons.format_list_numbered_rounded,
            tooltip: 'Numbered list',
            onPressed: () => _list(true),
          ),
          _toolbarButton(
            icon: Icons.format_quote_rounded,
            tooltip: 'Quote',
            onPressed: () => _wrapBlock('blockquote'),
          ),
          _toolbarButton(
            icon: Icons.code_rounded,
            tooltip: 'Inline code',
            onPressed: () => _wrapInline('<code>', '</code>'),
          ),
          _toolbarButton(
            icon: Icons.link_rounded,
            tooltip: 'Link',
            onPressed: _insertLink,
          ),
          _toolbarButton(
            icon: Icons.horizontal_rule_rounded,
            tooltip: 'Divider',
            onPressed: () => _insert('\n<hr>\n'),
          ),
          _toolbarButton(
            icon: Icons.format_clear_rounded,
            tooltip: 'Clear formatting',
            onPressed: _clearFormatting,
          ),
          const VerticalDivider(width: 12),
          _toolbarButton(
            icon: _preview ? Icons.edit_rounded : Icons.visibility_rounded,
            tooltip: _preview ? 'Back to editing' : 'Preview',
            active: _preview,
            onPressed: () => setState(() => _preview = !_preview),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plain = widget.html.replaceAll(RegExp(r'<[^>]+>'), ' ').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.label}${widget.required ? ' *' : ''}',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _toolbar(),
              ),
              const Divider(height: 1),
              if (_preview)
                Container(
                  constraints: const BoxConstraints(minHeight: 140),
                  padding: const EdgeInsets.all(14),
                  child: _HtmlPreview(
                    html: _controller.text.trim().isEmpty
                        ? '<p><em>Nothing to preview yet.</em></p>'
                        : _controller.text,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: TextField(
                    controller: _controller,
                    minLines: widget.minLines,
                    maxLines: widget.maxLines,
                    keyboardType: TextInputType.multiline,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      height: 1.45,
                    ),
                    decoration: InputDecoration(
                      hintText: widget.hint,
                      helperText:
                          'HTML formatting is supported (bold, links, lists…).',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (value) {
                      _lastValue = value;
                      widget.onChanged(value);
                      setState(() {});
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Row(
                  children: [
                    Text(
                      '${plain.replaceAll(RegExp(r'\s+'), ' ').length} characters',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _preview ? 'Preview' : 'Source',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/* ------------------------------- HTML preview ----------------------------- */

class _InlineStyle {
  _InlineStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.code = false,
    this.link,
  });

  bool bold;
  bool italic;
  bool underline;
  bool strike;
  bool code;
  String? link;

  _InlineStyle copy() => _InlineStyle(
    bold: bold,
    italic: italic,
    underline: underline,
    strike: strike,
    code: code,
    link: link,
  );
}

class _TextRun {
  const _TextRun(this.text, this.style);

  final String text;
  final _InlineStyle style;
}

class _HtmlBlock {
  const _HtmlBlock({
    required this.runs,
    this.heading,
    this.listType,
    this.quote = false,
    this.codeBlock = false,
  });

  final List<_TextRun> runs;
  final int? heading;
  final String? listType;
  final bool quote;
  final bool codeBlock;

  String get plainText => runs.map((run) => run.text).join();
}

String _decodeEntities(String value) => value
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'");

List<_HtmlBlock> _parseHtml(String html) {
  final blocks = <_HtmlBlock>[];
  var runs = <_TextRun>[];
  final style = _InlineStyle();
  int? heading;
  String? listType;
  var quote = false;
  var codeBlock = false;

  void flush() {
    final hasContent = runs.any((run) => run.text.trim().isNotEmpty);
    if (hasContent) {
      blocks.add(
        _HtmlBlock(
          runs: List<_TextRun>.from(runs),
          heading: heading,
          listType: listType,
          quote: quote,
          codeBlock: codeBlock,
        ),
      );
    }
    runs = <_TextRun>[];
    heading = null;
    listType = null;
    quote = false;
    codeBlock = false;
  }

  void append(String text) {
    if (text.isEmpty) return;
    runs.add(_TextRun(text, style.copy()));
  }

  final tagPattern = RegExp(r'<[^>]+>');
  var index = 0;
  for (final match in tagPattern.allMatches(html)) {
    if (match.start > index) {
      append(_decodeEntities(html.substring(index, match.start)));
    }
    final tag = match.group(0)!.toLowerCase();
    final closing = tag.startsWith('</');
    final nameMatch = RegExp(r'</?\s*([a-zA-Z0-9]+)').firstMatch(tag);
    final name = nameMatch?.group(1) ?? '';
    final selfClosing = tag.endsWith('/>');
    switch (name) {
      case 'p':
        if (closing) {
          flush();
        }
        break;
      case 'div':
        if (closing) flush();
        break;
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        if (closing) {
          flush();
        } else {
          heading = int.parse(name.substring(1));
        }
        break;
      case 'ul':
      case 'ol':
        if (closing) {
          flush();
          listType = null;
        } else {
          flush();
          listType = name;
        }
        break;
      case 'li':
        if (closing) {
          final savedList = listType;
          final savedHeading = heading;
          final savedQuote = quote;
          flush();
          listType = savedList;
          heading = savedHeading;
          quote = savedQuote;
        } else {
          flush();
        }
        break;
      case 'blockquote':
        if (closing) {
          flush();
        } else {
          quote = true;
        }
        break;
      case 'pre':
        if (closing) {
          codeBlock = false;
          flush();
        } else {
          codeBlock = true;
        }
        break;
      case 'strong':
      case 'b':
        style.bold = !closing;
        break;
      case 'em':
      case 'i':
        style.italic = !closing;
        break;
      case 'u':
        style.underline = !closing;
        break;
      case 's':
      case 'strike':
      case 'del':
        style.strike = !closing;
        break;
      case 'code':
        style.code = !closing;
        break;
      case 'a':
        if (closing) {
          style.link = null;
        } else {
          final href = RegExp('href\\s*=\\s*["\']([^"\']+)')
              .firstMatch(tag)
              ?.group(1);
          style.link = href == null ? '' : _decodeEntities(href);
        }
        break;
      case 'br':
        append('\n');
        break;
      case 'hr':
        flush();
        blocks.add(const _HtmlBlock(runs: <_TextRun>[]));
        break;
      default:
        break;
    }
    if (selfClosing && name == 'br') {
      append('\n');
    }
    index = match.end;
  }
  if (index < html.length) {
    append(_decodeEntities(html.substring(index)));
  }
  flush();
  return blocks;
}

class _HtmlPreview extends StatelessWidget {
  const _HtmlPreview({required this.html});

  final String html;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocks = _parseHtml(html);
    if (blocks.isEmpty) {
      return Text(
        'Nothing to preview yet.',
        style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
      );
    }
    final children = <Widget>[];
    var orderedIndex = 0;
    for (final block in blocks) {
      if (block.plainText.trim().isEmpty) {
        children.add(const Divider(height: 18));
        continue;
      }
      TextStyle baseStyle;
      if (block.heading != null) {
        final size = switch (block.heading) {
          1 => 24.0,
          2 => 21.0,
          3 => 18.0,
          _ => 16.0,
        };
        baseStyle = TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onSurface,
        );
      } else if (block.codeBlock) {
        baseStyle = const TextStyle(fontFamily: 'monospace', fontSize: 13);
      } else {
        baseStyle = theme.textTheme.bodyMedium ?? const TextStyle();
      }
      if (block.quote) {
        baseStyle = baseStyle.copyWith(
          fontStyle: FontStyle.italic,
          color: theme.colorScheme.onSurfaceVariant,
        );
      }
      final spans = block.runs.map((run) {
        var style = baseStyle.copyWith(
          fontWeight: run.style.bold ? FontWeight.w700 : baseStyle.fontWeight,
          fontStyle: run.style.italic ? FontStyle.italic : baseStyle.fontStyle,
          decoration: _decoration(run.style),
          color: run.style.link != null
              ? theme.colorScheme.primary
              : baseStyle.color,
          fontFamily: (run.style.code || block.codeBlock)
              ? 'monospace'
              : baseStyle.fontFamily,
        );
        return TextSpan(text: run.text, style: style);
      }).toList();
      Widget text = Text.rich(TextSpan(children: spans));
      if (block.listType != null) {
        final marker = block.listType == 'ol' ? '${++orderedIndex}.' : '•';
        text = Padding(
          padding: const EdgeInsets.only(left: 6, top: 2, bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 24, child: Text(marker)),
              Expanded(child: text),
            ],
          ),
        );
      } else {
        orderedIndex = 0;
      }
      children.add(
        Padding(padding: const EdgeInsets.only(bottom: 8), child: text),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  TextDecoration _decoration(_InlineStyle style) {
    final decorations = <TextDecoration>[
      if (style.underline) TextDecoration.underline,
      if (style.strike) TextDecoration.lineThrough,
      if (style.link != null) TextDecoration.underline,
    ];
    if (decorations.isEmpty) return TextDecoration.none;
    return TextDecoration.combine(decorations);
  }
}
