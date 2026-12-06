import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../data/models/credit_card.dart';

class CreditCardFace extends StatefulWidget {
  const CreditCardFace({
    super.key,
    required this.card,
    required this.selected,
    required this.flipped,
    required this.onTap,
    this.onLongPress,
    this.onDragUpdate,
    this.onDragEnd,
  });

  final CreditCard card;
  final bool selected;
  final bool flipped;
  final VoidCallback onTap;

  /// Long press starts reordering (the carousel shows it following the finger).
  final VoidCallback? onLongPress;

  /// Drag movements while a reorder is in progress, and its completion.
  final ValueChanged<Offset>? onDragUpdate;
  final VoidCallback? onDragEnd;

  @override
  State<CreditCardFace> createState() => _CreditCardFaceState();
}

class _CreditCardFaceState extends State<CreditCardFace>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flip;

  @override
  void initState() {
    super.initState();
    _flip = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
      value: widget.flipped ? 1 : 0,
    );
  }

  @override
  void didUpdateWidget(covariant CreditCardFace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flipped != widget.flipped) {
      if (widget.flipped) {
        _flip.forward();
      } else {
        _flip.reverse();
      }
    }
    if (!widget.selected && oldWidget.selected) {
      _flip.value = 0;
    }
  }

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    return GestureDetector(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onPanStart: widget.onDragUpdate == null ? null : (_) {},
      onPanUpdate: widget.onDragUpdate == null
          ? null
          : (details) => widget.onDragUpdate!(details.delta),
      onPanEnd: widget.onDragEnd == null ? null : (_) => widget.onDragEnd!(),
      onPanCancel: widget.onDragEnd,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 400),
        opacity: widget.selected ? 1 : 0.5,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 400),
          scale: widget.selected ? 1 : 0.94,
          child: SizedBox(
            // Fill the slot the carousel gives us, up to the card's design
            // width, so it never overflows on narrow phones.
            width: double.infinity,
            height: 176,
            child: AnimatedBuilder(
              animation: _flip,
              builder: (context, _) {
                final angle = _flip.value * math.pi;
                final showingFront = _flip.value < 0.5;
                final matrix = Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateY(angle);
                final face = showingFront
                    ? _FrontFace(card: card)
                    : Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()..rotateY(math.pi),
                        child: _BackFace(card: card, showCvv: widget.flipped),
                      );
                return Transform(
                  alignment: Alignment.center,
                  transform: matrix,
                  child: card.frozen
                      ? ColorFiltered(
                          colorFilter: const ColorFilter.matrix(<double>[
                            0.2126,
                            0.7152,
                            0.0722,
                            0,
                            0,
                            0.2126,
                            0.7152,
                            0.0722,
                            0,
                            0,
                            0.2126,
                            0.7152,
                            0.0722,
                            0,
                            0,
                            0,
                            0,
                            0,
                            1,
                            0,
                          ]),
                          child: face,
                        )
                      : face,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _FrontFace extends StatelessWidget {
  const _FrontFace({required this.card});

  final CreditCard card;

  @override
  Widget build(BuildContext context) {
    final light = _isLightCard(card);
    final ink = _ink(card, light);
    final muted = ink.withValues(alpha: light ? 0.55 : 0.6);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(card),
      child: Stack(
        children: [
          if (card.art.trim().isNotEmpty)
            Positioned(
              right: -6,
              top: 18,
              child: Text(
                card.art,
                style: TextStyle(
                  fontSize: 96,
                  color: ink.withValues(alpha: card.artOpacity),
                  height: 1,
                ),
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      card.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sans(
                        size: 14,
                        color: ink,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _NetworkMark(card: card, ink: ink),
                ],
              ),
              Row(
                children: [
                  _Emblem(card: card, ink: ink),
                  const Spacer(),
                  if (card.frozen)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'FROZEN',
                        style: AppTypography.sans(
                          size: 9,
                          color: ink,
                          letterSpacing: 1,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                '••••  ••••  ••••  ${card.last4}',
                style: AppTypography.sans(
                  size: 14,
                  color: ink,
                  letterSpacing: 3,
                  height: 1.1,
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _CardLabel(
                      label: 'CARDHOLDER',
                      value: card.cardHolder.isEmpty
                          ? '—'
                          : card.cardHolder.toUpperCase(),
                      color: ink,
                      muted: muted,
                    ),
                  ),
                  _CardLabel(
                    label: 'EXPIRES',
                    value: card.expiry.isEmpty ? '—' : card.expiry,
                    color: ink,
                    muted: muted,
                    alignEnd: true,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The brand mark on the front. Mastercard and RuPay are drawn rather than
/// typed; the rest use their short name.
class _NetworkMark extends StatelessWidget {
  const _NetworkMark({required this.card, required this.ink});

  final CreditCard card;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final light = _isLightCard(card);
    if (card.network == CardNetwork.mastercard) {
      return SizedBox(
        width: 40,
        height: 24,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 2,
              child: Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: Color(0xFFEB001B),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              left: 12,
              top: 2,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: const Color(0xFFF79E1B),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.transparent),
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (card.network == CardNetwork.visa) {
      return Text(
        'VISA',
        style: AppTypography.sans(
          size: 15,
          color: light ? const Color(0xFF1A1F71) : Colors.white,
          weight: FontWeight.w700,
          letterSpacing: 1.5,
          style: FontStyle.italic,
        ),
      );
    }
    if (card.network == CardNetwork.other) {
      return const SizedBox.shrink();
    }
    return Text(
      card.network.mark,
      style: AppTypography.sans(
        size: card.network == CardNetwork.amex ? 12 : 13,
        color: ink,
        weight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
    );
  }
}

/// The chip / contactless / bank emblem on the face.
class _Emblem extends StatelessWidget {
  const _Emblem({required this.card, required this.ink});

  final CreditCard card;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    switch (card.emblem) {
      case CardEmblem.none:
        return const SizedBox(height: 28);
      case CardEmblem.contactless:
        return Icon(Icons.wifi_rounded, size: 26, color: ink.withValues(alpha: 0.85));
      case CardEmblem.bank:
        return Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: ink.withValues(alpha: 0.28)),
              ),
              alignment: Alignment.center,
              child: Text(
                card.name.isEmpty ? 'B' : card.name[0].toUpperCase(),
                style: AppTypography.sans(
                  size: 14,
                  color: ink,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      case CardEmblem.chip:
        return Container(
          width: 38,
          height: 28,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF3D98B), Color(0xFFB8913D)],
            ),
          ),
        );
    }
  }
}

bool _isLightCard(CreditCard card) {
  if (card.backgroundImagePath == null || card.backgroundImagePath!.isEmpty) {
    if (card.gradient.length >= 2) {
      return card.gradient.first.computeLuminance() > 0.6;
    }
  }
  return false;
}

Color _ink(CreditCard card, bool light) {
  if (card.monochromeText) {
    return light ? const Color(0xFF2A2A2A) : Colors.white70;
  }
  return light ? const Color(0xFF15140F) : Colors.white;
}

class _BackFace extends StatelessWidget {
  const _BackFace({required this.card, required this.showCvv});

  final CreditCard card;
  final bool showCvv;

  @override
  Widget build(BuildContext context) {
    final light = _isLightCard(card);
    final ink = _ink(card, light);
    final muted = ink.withValues(alpha: 0.55);
    return Container(
      decoration: _cardDecoration(card),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 38,
            color: Colors.black.withValues(alpha: light ? 0.5 : 0.62),
            margin: const EdgeInsets.only(top: 22),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 30,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFFFFFDF5),
                          Color(0xFFFFFDF5),
                          Color(0xFFDDD8CC),
                          Color(0xFFDDD8CC),
                        ],
                        stops: [0, 0.45, 0.45, 1],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    showCvv && card.cvv.isNotEmpty ? card.cvv : '•••',
                    style: AppTypography.sans(
                      size: 14,
                      color: const Color(0xFF111111),
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: Row(
              children: [
                Text(
                  showCvv ? 'CVV · tap to hide' : 'CVV · tap to show',
                  style: AppTypography.sans(size: 12, color: muted),
                ),
                const Spacer(),
                if (card.cardHolder.isNotEmpty)
                  Flexible(
                    child: Text(
                      card.cardHolder.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sans(
                        size: 11,
                        color: muted,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration(CreditCard card) {
  final image = _backgroundImage(card);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(24),
    gradient: image == null
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: card.gradient.length >= 2
                ? card.gradient
                : const [Color(0xFF1B1B2F), Color(0xFF0A0A12)],
          )
        : null,
    image: image,
    border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.32),
        blurRadius: 40,
        spreadRadius: -8,
        offset: const Offset(0, 18),
      ),
    ],
  );
}

DecorationImage? _backgroundImage(CreditCard card) {
  final path = card.backgroundImagePath;
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  if (!file.existsSync()) return null;
  return DecorationImage(
    image: FileImage(file),
    fit: BoxFit.cover,
    colorFilter: ColorFilter.mode(
      Colors.black.withValues(alpha: 0.42),
      BlendMode.darken,
    ),
  );
}

class _CardLabel extends StatelessWidget {
  const _CardLabel({
    required this.label,
    required this.value,
    required this.color,
    required this.muted,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color color;
  final Color muted;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.sans(
            size: 8,
            color: muted,
            letterSpacing: 1.12,
          ),
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.sans(size: 13, color: color),
        ),
      ],
    );
  }
}
