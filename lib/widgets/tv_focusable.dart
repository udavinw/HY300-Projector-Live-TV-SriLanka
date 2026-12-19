import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Makes anything selectable with a D-pad remote (arrow keys + OK), an air
/// mouse or touch. The builder receives the focus state so each widget
/// can style its own focused look.
class TvFocusable extends StatefulWidget {
  const TvFocusable({
    super.key,
    required this.builder,
    this.onSelect,
    this.onTap,
    this.onFocusChange,
    this.onMenu,
    this.focusNode,
    this.autofocus = false,
    this.scrollIntoView = false,
  });

  final Widget Function(BuildContext context, bool focused) builder;
  final VoidCallback? onSelect;

  /// A click or touch, when it should do more than [onSelect] (which it
  /// runs otherwise). Either way the item takes focus first.
  final VoidCallback? onTap;
  final ValueChanged<bool>? onFocusChange;

  /// The remote's ≡ Menu button while this item has focus.
  final VoidCallback? onMenu;

  /// Optional external node, e.g. to move focus here from code.
  final FocusNode? focusNode;
  final bool autofocus;

  /// Keep the item centred in its scroll view as focus moves through a grid.
  final bool scrollIntoView;

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  final FocusNode _ownNode = FocusNode();
  FocusNode get _node => widget.focusNode ?? _ownNode;
  bool _focused = false;
  bool _focusFromPointer = false;

  @override
  void dispose() {
    _ownNode.dispose();
    super.dispose();
  }

  /// In the remote's mouse-pointer mode, moving the pointer over an item
  /// highlights it just like the arrow keys do. Only real movement counts:
  /// a pointer resting on screen must not steal focus when the layout
  /// changes under it (Flutter reports that as an "enter" without movement).
  void _handleHover(PointerHoverEvent event) {
    if (_node.hasFocus || event.delta == Offset.zero) return;
    _focusFromPointer = true;
    _node.requestFocus();
  }

  /// A click moves focus here like the remote would, so whatever had focus
  /// (such as the open side menu) lets go of it.
  void _handleTap() {
    if (!_node.hasFocus) {
      _focusFromPointer = true;
      _node.requestFocus();
    }
    (widget.onTap ?? widget.onSelect)?.call();
  }

  void _handleFocus(bool focused) {
    setState(() => _focused = focused);
    widget.onFocusChange?.call(focused);
    final fromPointer = _focusFromPointer;
    _focusFromPointer = false;
    // Don't scroll the grid out from under a pointer.
    if (focused && widget.scrollIntoView && !fromPointer) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final detector = FocusableActionDetector(
      focusNode: _node,
      autofocus: widget.autofocus,
      onFocusChange: _handleFocus,
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onSelect?.call();
            return null;
          },
        ),
      },
      child: MouseRegion(
        onHover: _handleHover,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: widget.builder(context, _focused),
        ),
      ),
    );
    if (widget.onMenu == null) return detector;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.contextMenu) {
          widget.onMenu!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: detector,
    );
  }
}
