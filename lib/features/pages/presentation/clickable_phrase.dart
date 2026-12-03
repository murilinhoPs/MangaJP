import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'ocr_char_index.dart';

/// Tappable phrase. The pointer turns into a hand only over a real glyph,
/// so empty space around a centered line stays the normal cursor.
class ClickablePhrase extends StatefulWidget {
  const ClickablePhrase({
    super.key,
    required this.onTapDown,
    required this.child,
  });

  final GestureTapDownCallback onTapDown;
  final Widget child;

  @override
  State<ClickablePhrase> createState() => _ClickablePhraseState();
}

class _ClickablePhraseState extends State<ClickablePhrase> {
  var _overGlyph = false;

  void _setOver(bool value) {
    if (_overGlyph == value) {
      return;
    }
    setState(() => _overGlyph = value);
  }

  void _onHover(PointerHoverEvent event) {
    final paragraph = _paragraph();
    if (paragraph == null) {
      _setOver(false);
      return;
    }
    final local = paragraph.globalToLocal(event.position);
    _setOver(charIndexAt(paragraph, local) != null);
  }

  RenderParagraph? _paragraph() {
    RenderParagraph? found;
    void walk(RenderObject node) {
      if (found != null) {
        return;
      }
      if (node is RenderParagraph) {
        found = node;
        return;
      }
      node.visitChildren(walk);
    }

    final root = context.findRenderObject();
    if (root != null) {
      walk(root);
    }
    return found;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: _overGlyph ? SystemMouseCursors.click : MouseCursor.defer,
      onHover: _onHover,
      onExit: (_) => _setOver(false),
      child: GestureDetector(onTapDown: widget.onTapDown, child: widget.child),
    );
  }
}
