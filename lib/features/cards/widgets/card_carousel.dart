import 'package:flutter/material.dart';

import '../../../core/state/providers.dart';
import '../../../data/models/credit_card.dart';
import 'credit_card_face.dart';

/// Swipeable, reorderable strip of credit-card faces.
///
/// * Horizontal swipe centres the next/previous card and selects it, so the
///   details below always match the card in view.
/// * A tap on the centred card flips it (CVV).
/// * A long press on the centred card starts reorder mode: the card follows
///   your finger while the others make room. Drop it to save the new order.
class CardCarousel extends StatefulWidget {
  const CardCarousel({
    super.key,
    required this.cards,
    required this.selected,
    required this.flipped,
    required this.onSelect,
    required this.onFlip,
    required this.onReorder,
    this.height = 196,
  });

  final List<CreditCard> cards;

  /// Selected card **id** — survives removal and reordering.
  final String? selected;
  final bool flipped;
  final ValueChanged<int> onSelect;
  final ValueChanged<bool> onFlip;

  /// The cards in their new order (same instances, new sequence).
  final ValueChanged<List<CreditCard>> onReorder;
  final double height;

  @override
  State<CardCarousel> createState() => _CardCarouselState();
}

class _CardCarouselState extends State<CardCarousel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _jiggle;
  late final PageController _pages;

  int _dragging = -1;
  int _hoverIndex = -1;
  double _dragDx = 0;

  @override
  void initState() {
    super.initState();
    _jiggle = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _pages = PageController(
      viewportFraction: _viewportFraction(MediaQuery.of(context).size.width),
      initialPage: _selectedIndex,
    );
  }

  @override
  void didUpdateWidget(covariant CardCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragging != -1) return;
    final target = _selectedIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pages.hasClients) return;
      if ((_pages.page?.round() ?? 0) != target) {
        _pages.animateToPage(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _jiggle.dispose();
    _pages.dispose();
    super.dispose();
  }

  int get _selectedIndex {
    final id = widget.selected;
    if (id == null) return 0;
    final i = widget.cards.indexWhere((c) { final card = c; return card.id == id; });
    return i < 0 ? 0 : i;
  }  double _viewportFraction(double width) {
    final cardWidth = (width - 56).clamp(248.0, 320.0);
    return (cardWidth / width).clamp(0.62, 0.86);
  }

  double get _slotWidth =>
      (MediaQuery.of(context).size.width - 56).clamp(248.0, 320.0) + 10;

  void _startDrag(int index) {
    if (widget.cards.length < 2) return;
    Haptics.medium();
    setState(() {
      _dragging = index;
      _hoverIndex = index;
      _dragDx = 0;
    });
    _jiggle.repeat(reverse: true);
  }

  void _updateDrag(Offset delta) {
    if (_dragging == -1) return;
    setState(() {
      _dragDx += delta.dx;
      final from = _dragging;
      final slots = (_dragDx / _slotWidth).round();
      _hoverIndex = (from + slots).clamp(0, widget.cards.length - 1);
    });
  }

  void _endDrag() {
    if (_dragging == -1) return;
    final from = _dragging;
    final to = _hoverIndex.clamp(0, widget.cards.length - 1);
    setState(() {
      _dragging = -1;
      _hoverIndex = -1;
      _dragDx = 0;
    });
    _jiggle
      ..stop()
      ..value = 0;
    if (from != to) {
      final list = List<CreditCard>.of(widget.cards);
      final moved = list.removeAt(from);
      list.insert(to, moved);
      Haptics.light();
      widget.onReorder(list);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients) _pages.jumpToPage(to);
      });
    } else {
      _pages.jumpToPage(from);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedIndex;
    return SizedBox(
      height: widget.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PageView.builder(
            controller: _pages,
            physics: _dragging == -1
                ? const PageScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            itemCount: widget.cards.length,
            onPageChanged: (index) {
              if (_dragging != -1) return;
              if (widget.flipped) widget.onFlip(false);
              widget.onSelect(index);
            },
            itemBuilder: (context, index) {
              return AnimatedBuilder(
                animation: _pages,
                builder: (context, _) {
                  var page = selected.toDouble();
                  if (_pages.hasClients && _pages.position.hasContentDimensions) {
                    page = _pages.page ?? page;
                  }
                  final distance = (index - page).abs().clamp(0.0, 1.0);
                  final dragged = index == _dragging;
                  final becomingDrag = !dragged && _dragging != -1;
                  final scale = dragged ? 1.04 : 1 - distance * 0.1;
                  final wobble = _jiggle.isAnimating
                      ? 0.012 *
                            (_jiggle.value * 2 - 1) *
                            (index.isEven ? 1 : -1)
                      : 0.0;
                  // While dragging, cards between the origin and the hover
                  // slot slide over to make room.
                  double shift = 0;
                  if (becomingDrag && _hoverIndex != _dragging) {
                    final lo =
                        _hoverIndex < _dragging ? _hoverIndex : _dragging + 1;
                    final hi =
                        _hoverIndex < _dragging ? _dragging - 1 : _hoverIndex;
                    if (index >= lo && index <= hi) {
                      shift = _hoverIndex > _dragging ? -1 : 1;
                    }
                  }
                  final card = CreditCardFace(
                    card: widget.cards[index],
                    selected: index == selected,
                    flipped: index == selected && widget.flipped,
                    onTap: () {
                      if (_dragging != -1) return;
                      if (_pages.hasClients &&
                          (_pages.page?.round() ?? index) != index) {
                        _pages.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                        );
                        return;
                      }
                      widget.onFlip(!widget.flipped);
                    },
                    onLongPress: () => _startDrag(index),
                    onDragUpdate: _updateDrag,
                    onDragEnd: _endDrag,
                  );
                  return Center(
                    child: Transform.translate(
                      offset: Offset(
                        dragged ? _dragDx : shift * _slotWidth,
                        0,
                      ),
                      child: Transform.rotate(
                        angle: wobble,
                        child: Transform.scale(scale: scale, child: card),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
