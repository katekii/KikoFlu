import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';

/// A horizontal list with previous/next buttons, since a mouse wheel scrolls
/// vertically and there is otherwise no visible way to page sideways on PC.
class ScrollRow extends StatefulWidget {
  const ScrollRow({
    super.key,
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
    this.itemWidth = 175,
    this.spacing = 16,
  });

  final double height, itemWidth, spacing;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<ScrollRow> createState() => _ScrollRowState();
}

class _ScrollRowState extends State<ScrollRow> {
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    // The arrows need the content width, known only after the first layout.
    // shortcut: not re-evaluated on window resize until the next scroll.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _page(int direction) {
    final position = _controller.position;
    _controller.animateTo(
      (position.pixels + direction * position.viewportDimension * 0.8).clamp(
        0.0,
        position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Widget _arrow(bool visible, int direction, String tooltip) => Visibility(
        visible: visible,
        child: IconButton.filledTonal(
          tooltip: tooltip,
          icon: Icon(direction < 0 ? Icons.chevron_left : Icons.chevron_right),
          onPressed: () => _page(direction),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SizedBox(
      height: widget.height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ListView.separated(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            itemCount: widget.itemCount,
            separatorBuilder: (_, __) => SizedBox(width: widget.spacing),
            itemBuilder: (context, index) => SizedBox(
              width: widget.itemWidth,
              child: widget.itemBuilder(context, index),
            ),
          ),
          ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              final ready = _controller.hasClients &&
                  _controller.position.hasContentDimensions;
              final offset = ready ? _controller.offset : 0.0;
              final max = ready ? _controller.position.maxScrollExtent : 0.0;
              return Row(
                children: [
                  _arrow(offset > 0, -1, s.previousPage),
                  const Spacer(),
                  _arrow(offset < max, 1, s.nextPage),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
