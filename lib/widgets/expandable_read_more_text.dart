import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';

class ExpandableReadMoreText extends StatefulWidget {
  final String text;
  final int trimLines;
  final TextStyle? style;
  final TextStyle? linkStyle;
  final Color? linkColor;
  final String? readMoreText;
  final String? readLessText;

  const ExpandableReadMoreText({
    super.key,
    required this.text,
    this.trimLines = 4,
    this.style,
    this.linkStyle,
    this.linkColor,
    this.readMoreText,
    this.readLessText,
  });

  @override
  State<ExpandableReadMoreText> createState() => _ExpandableReadMoreTextState();
}

class _ExpandableReadMoreTextState extends State<ExpandableReadMoreText> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final value = widget.text.trim();
    if (value.isEmpty) return const SizedBox.shrink();

    final defaultStyle =
        widget.style ??
        const TextStyle(fontSize: 13, color: Color(0xFF212121), height: 1.45);

    final linkColor = widget.linkColor ?? const Color(0xFFE06500);
    final effectiveLinkStyle =
        widget.linkStyle ??
        TextStyle(
          color: linkColor,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Measure text with TextPainter
        final span = TextSpan(text: value, style: defaultStyle);
        final tp = TextPainter(
          text: span,
          textDirection: Directionality.of(context),
          maxLines: widget.trimLines,
        );
        tp.layout(maxWidth: constraints.maxWidth);

        final isOverflowing = tp.didExceedMaxLines;

        if (!isOverflowing) {
          return Text(value, style: defaultStyle);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOut,
              alignment: Alignment.topLeft,
              child: Text(
                value,
                maxLines: _isExpanded ? null : widget.trimLines,
                overflow: _isExpanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: defaultStyle,
              ),
            ),
            const SizedBox(height: 5),
            InkWell(
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _isExpanded
                          ? widget.readLessText ??
                                tr('Sembunyikan', 'Show less')
                          : widget.readMoreText ??
                                tr('Lihat Selengkapnya', 'Read more'),
                      style: effectiveLinkStyle,
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      _isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: linkColor,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
