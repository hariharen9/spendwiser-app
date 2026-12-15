import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/pressable.dart';
import '../../../data/persistence/pin_vault.dart';

enum PinSheetMode { setup, change, verify }

class PinSetupSheet extends ConsumerStatefulWidget {
  const PinSetupSheet({
    super.key,
    this.mode = PinSheetMode.setup,
    this.titleOverride,
    this.subtitleOverride,
    this.onVerified,
  });

  final PinSheetMode mode;
  final String? titleOverride;
  final String? subtitleOverride;
  final VoidCallback? onVerified;

  @override
  ConsumerState<PinSetupSheet> createState() => _PinSetupSheetState();
}

class _PinSetupSheetState extends ConsumerState<PinSetupSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shakeController;
  late final Animation<double> _shakeAnimation;

  int _step = 0;
  String _pin = '';
  String _firstNew = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _shakeAnimation =
        TweenSequence<double>([
          TweenSequenceItem(tween: Tween(begin: 0.0, end: -12.0), weight: 1),
          TweenSequenceItem(tween: Tween(begin: -12.0, end: 12.0), weight: 2),
          TweenSequenceItem(tween: Tween(begin: 12.0, end: -8.0), weight: 2),
          TweenSequenceItem(tween: Tween(begin: -8.0, end: 8.0), weight: 2),
          TweenSequenceItem(tween: Tween(begin: 8.0, end: 0.0), weight: 1),
        ]).animate(
          CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut),
        );
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  String get _title {
    if (widget.titleOverride != null && _step == 0) {
      return widget.titleOverride!;
    }
    switch (widget.mode) {
      case PinSheetMode.setup:
        return _step == 0 ? 'Set a 4-digit PIN' : 'Confirm your PIN';
      case PinSheetMode.change:
        if (_step == 0) return 'Enter current PIN';
        if (_step == 1) return 'Enter new 4-digit PIN';
        return 'Confirm new PIN';
      case PinSheetMode.verify:
        return widget.titleOverride ?? 'Enter your PIN';
    }
  }

  String get _subtitle {
    if (widget.subtitleOverride != null && _step == 0) {
      return widget.subtitleOverride!;
    }
    switch (widget.mode) {
      case PinSheetMode.setup:
        return _step == 0
            ? 'Stored as an encrypted hash on this device only.'
            : 'Re-enter your 4-digit PIN to confirm.';
      case PinSheetMode.change:
        if (_step == 0) return 'Verify your identity to change PIN.';
        if (_step == 1) return 'Choose a new 4-digit PIN.';
        return 'Re-enter your new PIN to confirm.';
      case PinSheetMode.verify:
        return widget.subtitleOverride ?? 'Verify your PIN to continue.';
    }
  }

  void _triggerError(String msg) {
    Haptics.heavy();
    setState(() {
      _error = msg;
      _pin = '';
    });
    _shakeController.forward(from: 0);
  }

  void _append(String digit) {
    if (_pin.length >= 4) return;
    Haptics.light();
    setState(() {
      _error = null;
      _pin += digit;
    });

    if (_pin.length == 4) {
      _handleCompletePin();
    }
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    Haptics.light();
    setState(() {
      _error = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  void _handleCompletePin() {
    final entered = _pin;
    switch (widget.mode) {
      case PinSheetMode.setup:
        if (_step == 0) {
          setState(() {
            _firstNew = entered;
            _step = 1;
            _pin = '';
          });
        } else {
          if (entered == _firstNew) {
            ref.read(securityProvider.notifier).setPin(entered).then((_) {
              if (!mounted) return;
              Haptics.medium();
              ref.read(toastProvider.notifier).show('PIN set successfully');
              Navigator.of(context).pop();
            });
          } else {
            _triggerError('PINs do not match. Try again.');
            setState(() {
              _step = 0;
              _firstNew = '';
            });
          }
        }
        break;

      case PinSheetMode.change:
        if (_step == 0) {
          if (PinVault.verify(entered)) {
            Haptics.light();
            setState(() {
              _step = 1;
              _pin = '';
            });
          } else {
            _triggerError('Incorrect current PIN');
          }
        } else if (_step == 1) {
          setState(() {
            _firstNew = entered;
            _step = 2;
            _pin = '';
          });
        } else {
          if (entered == _firstNew) {
            ref.read(securityProvider.notifier).setPin(entered).then((_) {
              if (!mounted) return;
              Haptics.medium();
              ref.read(toastProvider.notifier).show('PIN changed successfully');
              Navigator.of(context).pop();
            });
          } else {
            _triggerError('New PINs do not match. Try again.');
            setState(() {
              _step = 1;
              _firstNew = '';
            });
          }
        }
        break;

      case PinSheetMode.verify:
        if (PinVault.verify(entered)) {
          Haptics.medium();
          widget.onVerified?.call();
        } else {
          _triggerError('Incorrect PIN');
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(_title, subtitle: _subtitle),
        const SizedBox(height: 12),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: AppTypography.sans(size: 13, color: c.co),
            ),
          ),
        AnimatedBuilder(
          animation: _shakeAnimation,
          builder: (context, child) {
            return Transform.translate(
              offset: Offset(_shakeAnimation.value, 0),
              child: child,
            );
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(4, (index) {
              final isFilled = index < _pin.length;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: isFilled ? 16 : 14,
                height: isFilled ? 16 : 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isFilled ? (_error != null ? c.co : c.ac) : c.c2,
                  border: Border.all(
                    color: isFilled ? (_error != null ? c.co : c.ac) : c.ln,
                    width: 1.5,
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 24),
        for (final row in [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ]) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 24),
                SizedBox(
                  width: 72,
                  height: 72,
                  child: Pressable(
                    onTap: () => _append(row[i]),
                    scale: 0.92,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.c1.withValues(alpha: 0.9),
                        border: Border.all(color: c.ln.withValues(alpha: 0.6)),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        row[i],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'DMSans',
                          fontSize: 26,
                          fontWeight: FontWeight.w500,
                          height: 1.0,
                          color: c.tx,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 72, height: 72),
            const SizedBox(width: 24),
            SizedBox(
              width: 72,
              height: 72,
              child: Pressable(
                onTap: () => _append('0'),
                scale: 0.92,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.c1.withValues(alpha: 0.9),
                    border: Border.all(color: c.ln.withValues(alpha: 0.6)),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '0',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'DMSans',
                      fontSize: 26,
                      fontWeight: FontWeight.w500,
                      height: 1.0,
                      color: c.tx,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 24),
            SizedBox(
              width: 72,
              height: 72,
              child: Pressable(
                onTap: _backspace,
                scale: 0.92,
                child: Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.transparent,
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.backspace_outlined, size: 26, color: c.tx),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

