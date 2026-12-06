import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/state/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/premium_sheet.dart';
import '../../core/widgets/pressable.dart';
import '../../data/models/credit_card.dart';
import 'widgets/credit_card_face.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Add card — live, customisable card mock
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showAddCardSheet(BuildContext context) {
  return showAppSheet<void>(context, (_) => const _AddCardSheet());
}

/// Edit an existing card's appearance (colours, network, emblem, art, photo)
/// and details in the same live-preview flow.
Future<void> showEditCardSheet(BuildContext context, CreditCard card) {
  return showAppSheet<void>(context, (_) => _AddCardSheet(existing: card));
}

class _AddCardSheet extends ConsumerStatefulWidget {
  const _AddCardSheet({this.existing});

  final CreditCard? existing;

  @override
  ConsumerState<_AddCardSheet> createState() => _AddCardSheetState();
}

class _AddCardSheetState extends ConsumerState<_AddCardSheet> {
  final _name = TextEditingController();
  final _holder = TextEditingController();
  final _limit = TextEditingController();
  final _last4 = TextEditingController();
  final _statementDay = TextEditingController(text: '20');
  final _dueDay = TextEditingController(text: '10');
  final _opening = TextEditingController();
  final _rewardRate = TextEditingController(text: '0');
  final _expiry = TextEditingController(text: '09/29');
  final _cvv = TextEditingController();
  final _customTop = TextEditingController(text: '#0F3D3A');
  final _customBottom = TextEditingController(text: '#05100F');

  CardLook _theme = CardLook.emerald;
  CardNetwork _network = CardNetwork.visa;
  CardEmblem _emblem = CardEmblem.chip;
  String _art = '';
  bool _mono = false;
  String? _background;
  bool _flipped = false;
  bool _showCustomGradient = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _name.text = existing.name;
      _holder.text = existing.cardHolder;
      _limit.text = existing.limit.round().toString();
      _last4.text = existing.last4;
      _statementDay.text = existing.statementDay.toString();
      _dueDay.text = existing.dueDay.toString();
      _opening.text = existing.openingOutstanding.round().toString();
      _rewardRate.text = existing.rewardRate.toString();
      _expiry.text = existing.expiry;
      _cvv.text = existing.cvv;
      _network = existing.network;
      _emblem = existing.emblem;
      _art = existing.art;
      _mono = existing.monochromeText;
      _background = existing.backgroundImagePath;
      final match = _themeFor(existing.gradient);
      if (match != null) {
        _theme = match;
      } else {
        _showCustomGradient = true;
        _customTop.text = AppColors.toHex(existing.gradient.first);
        _customBottom.text = AppColors.toHex(existing.gradient.last);
      }
    } else {
      _holder.text = ref.read(settingsProvider).userName;
    }
  }

  CardLook? _themeFor(List<Color> gradient) {
    if (gradient.length < 2) return null;
    for (final look in CardLook.values) {
      if (look.gradient.length >= 2 &&
          look.gradient.first.toARGB32() == gradient.first.toARGB32() &&
          look.gradient.last.toARGB32() == gradient.last.toARGB32()) {
        return look;
      }
    }
    return null;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _holder,
      _limit,
      _last4,
      _statementDay,
      _dueDay,
      _opening,
      _rewardRate,
      _expiry,
      _cvv,
      _customTop,
      _customBottom,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _statement => int.tryParse(_statementDay.text) ?? 0;
  int get _due => int.tryParse(_dueDay.text) ?? 0;
  double get _limitValue => double.tryParse(_limit.text) ?? 0;
  String get _digits => _last4.text.trim();

  List<Color> get _gradient {
    if (_showCustomGradient) {
      final top = _parseHex(_customTop.text) ?? _theme.gradient.first;
      final bottom = _parseHex(_customBottom.text) ?? _theme.gradient.last;
      return [top, bottom];
    }
    return _theme.gradient;
  }

  CreditCard get _preview => CreditCard(
    id: 'preview',
    name: _name.text.trim().isEmpty ? 'NEW CARD' : _name.text.trim(),
    cardHolder: _holder.text.trim(),
    gradient: _gradient,
    last4: _digits.isEmpty ? '••••' : _digits,
    limit: _limitValue,
    statementDay: _statement.clamp(1, 28),
    dueDay: _due.clamp(1, 28),
    network: _network,
    emblem: _emblem,
    expiry: _expiry.text.trim().isEmpty ? '' : _expiry.text.trim(),
    cvv: _cvv.text.trim().isEmpty ? '•••' : _cvv.text.trim(),
    art: _art,
    monochromeText: _mono,
    backgroundImagePath: _background,
  );

  void _toast(String message) =>
      ref.read(toastProvider.notifier).show(message);

  Future<void> _pickPhoto() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        imageQuality: 82,
      );
      if (picked == null || !mounted) return;
      setState(() => _background = picked.path);
    } catch (_) {
      _toast('Could not open your photos. Try again or skip the photo.');
    }
  }

  Future<void> _add() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) return _toast('Name the card');
    if (_holder.text.trim().isEmpty) {
      return _toast('Enter the cardholder name');
    }
    if (_limitValue <= 0) return _toast('Enter a credit limit');
    if (_digits.length != 4 || int.tryParse(_digits) == null) {
      return _toast('Enter the last 4 digits');
    }
    if (_statement < 1 || _statement > 28 || _due < 1 || _due > 28) {
      return _toast('Billing days must be 1–28');
    }
    _saving = true;
    try {
      final existing = widget.existing;
      if (existing != null) {
        await ref
            .read(cardRepositoryProvider)
            .updateCard(
              existing.copyWith(
                name: _name.text.trim(),
                cardHolder: _holder.text.trim(),
                limit: _limitValue,
                last4: _digits,
                statementDay: _statement,
                dueDay: _due,
                openingOutstanding: double.tryParse(_opening.text) ?? 0,
                rewardRate: int.tryParse(_rewardRate.text) ?? 0,
                gradient: _gradient,
                network: _network,
                emblem: _emblem,
                expiry: _expiry.text.trim().isEmpty
                    ? '09/29'
                    : _expiry.text.trim(),
                cvv: _cvv.text.trim().isEmpty ? '•••' : _cvv.text.trim(),
                art: _art,
                monochromeText: _mono,
                backgroundImagePath: _background,
              ),
            );
      } else {
        await ref
            .read(cardRepositoryProvider)
            .addCard(
              name: _name.text.trim(),
              limit: _limitValue,
              last4: _digits,
              statementDay: _statement,
              dueDay: _due,
              cardHolder: _holder.text.trim(),
              openingOutstanding: double.tryParse(_opening.text) ?? 0,
              rewardRate: int.tryParse(_rewardRate.text) ?? 0,
              gradient: _gradient,
              network: _network,
              emblem: _emblem,
              expiry: _expiry.text.trim().isEmpty
                  ? '09/29'
                  : _expiry.text.trim(),
              cvv: _cvv.text.trim().isEmpty ? '•••' : _cvv.text.trim(),
              art: _art,
              monochromeText: _mono,
              backgroundImagePath: _background,
            );
      }
    } catch (error) {
      _saving = false;
      _toast('Could not save the card: $error');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref
        .read(toastProvider.notifier)
        .show(widget.existing == null ? 'Card added' : 'Card updated');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final preview = _preview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'cards',
          title: widget.existing == null ? 'Add card' : 'Customise card',
          subtitle: widget.existing == null
              ? 'Make it look like the card in your wallet.'
              : 'Change how this card looks and what it says.',
        ),
        const SizedBox(height: 16),
        // ── Live preview ──────────────────────────────────────────────────
        SizedBox(
          height: 200,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: CreditCardFace(
                card: preview,
                selected: true,
                flipped: _flipped,
                onTap: () => setState(() => _flipped = !_flipped),
              ),
            ),
          ),
        ),
        Center(
          child: Text(
            _flipped ? 'Tap to see the front' : 'Tap to flip · CVV',
            style: AppTypography.sans(size: 11, color: c.mu),
          ),
        ),
        const SizedBox(height: 14),
        // ── Design ────────────────────────────────────────────────────────
        const _StyleLabel('Design'),
        _ThemeStrip(
          selected: _showCustomGradient ? null : _theme,
          onSelect: (theme) => setState(() {
            _theme = theme;
            _showCustomGradient = false;
          }),
          onCustom: () => setState(() => _showCustomGradient = true),
          customActive: _showCustomGradient,
        ),
        if (_showCustomGradient) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _HexField(
                  label: 'Top',
                  controller: _customTop,
                  onChanged: () => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HexField(
                  label: 'Bottom',
                  controller: _customBottom,
                  onChanged: () => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const _StyleLabel('Or start from a preset'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in cardGradientPresets)
                _GradientSwatch(
                  preset: preset,
                  active:
                      _parseHex(_customTop.text)?.toARGB32() ==
                          preset.top.toARGB32() &&
                      _parseHex(_customBottom.text)?.toARGB32() ==
                          preset.bottom.toARGB32(),
                  onTap: () => setState(() {
                    _customTop.text = AppColors.toHex(preset.top);
                    _customBottom.text = AppColors.toHex(preset.bottom);
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _OptionButton(
                icon: 'image',
                label: _background == null ? 'Background photo' : 'Change photo',
                onTap: _pickPhoto,
              ),
            ),
            if (_background != null) ...[
              const SizedBox(width: 8),
              _OptionButton(
                icon: 'trash',
                label: 'Remove',
                danger: true,
                onTap: () => setState(() => _background = null),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        const _StyleLabel('Network'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final network in CardNetwork.values)
              AppPill(
                label: network.label,
                active: _network == network,
                onTap: () => setState(() => _network = network),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const _StyleLabel('Emblem'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final emblem in CardEmblem.values)
              AppPill(
                label: emblem.label,
                active: _emblem == emblem,
                onTap: () => setState(() => _emblem = emblem),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const _StyleLabel('Art'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final art in const ['', '✈', '🐯', '🏦', '🚗', '🌴', '⚡', '💎'])
              AppPill(
                label: art.isEmpty ? 'None' : art,
                active: _art == art,
                onTap: () => setState(() => _art = art),
              ),
          ],
        ),
        const SizedBox(height: 10),
        PremiumToggleRow(
          title: 'Muted text',
          subtitle: 'Use a softer colour for the card name and labels',
          value: _mono,
          onChanged: (value) => setState(() => _mono = value),
        ),
        const SizedBox(height: 18),
        // ── Card details ─────────────────────────────────────────────────
        const _StyleLabel('Card details'),
        const PremiumLabel('Card name', requiredField: true),
        PremiumField(
          controller: _name,
          hint: 'e.g. HDFC Millennia',
          icon: 'cards',
          capitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in const [
              'HDFC Millennia',
              'ICICI Amazon Pay',
              'Axis Neo',
              'SBI Card Prime',
            ])
              AppPill(
                label: preset,
                onTap: () => setState(() {
                  _name.text = preset;
                  _name.selection = TextSelection.collapsed(
                    offset: preset.length,
                  );
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        const PremiumLabel('Cardholder name', requiredField: true),
        PremiumField(
          controller: _holder,
          hint: 'Name on card',
          capitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        const PremiumLabel('Credit limit', requiredField: true),
        PremiumField(
          controller: _limit,
          hint: '0',
          number: true,
          large: true,
          prefix: '₹ ',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Last 4 digits', requiredField: true),
                  PremiumField(
                    controller: _last4,
                    hint: '0000',
                    number: true,
                    maxLength: 4,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Expiry'),
                  PremiumField(
                    controller: _expiry,
                    hint: 'MM/YY',
                    maxLength: 5,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Statement day'),
                  PremiumField(
                    controller: _statementDay,
                    hint: '1–28',
                    number: true,
                    maxLength: 2,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Due day'),
                  PremiumField(
                    controller: _dueDay,
                    hint: '1–28',
                    number: true,
                    maxLength: 2,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('CVV'),
                  PremiumField(
                    controller: _cvv,
                    hint: '•••',
                    number: true,
                    maxLength: 3,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Balance owed today'),
                  PremiumField(
                    controller: _opening,
                    hint: '0',
                    number: true,
                    prefix: '₹ ',
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Reward pts / ₹1,000'),
                  PremiumField(
                    controller: _rewardRate,
                    hint: '0',
                    number: true,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Leave the balance at 0 for a new card, or enter what the bank shows '
          'now if you already owe on it. Rewards stay hidden at 0.',
          style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: widget.existing == null ? 'Add card' : 'Save card',
          onTap: _add,
        ),
      ],
    );
  }
}

Color? _parseHex(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return null;
  value = value.replaceAll('#', '');
  if (value.length == 3) {
    value = value.split('').map((ch) => '$ch$ch').join();
  }
  if (value.length != 6) return null;
  final parsed = int.tryParse(value, radix: 16);
  if (parsed == null) return null;
  return Color(0xFF000000 | parsed);
}

typedef LoanTypePlaceholder = _Unused;

class _Unused {}

class _StyleLabel extends StatelessWidget {
  const _StyleLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: AppTypography.sans(
          size: 10,
          color: c.mu,
          letterSpacing: 1.2,
          weight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ThemeStrip extends StatelessWidget {
  const _ThemeStrip({
    required this.selected,
    required this.onSelect,
    required this.onCustom,
    required this.customActive,
  });

  final CardLook? selected;
  final ValueChanged<CardLook> onSelect;
  final VoidCallback onCustom;
  final bool customActive;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return SizedBox(
      height: 76,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        children: [
          for (final theme in CardLook.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Pressable(
                onTap: () => onSelect(theme),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 64,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: theme.gradient,
                        ),
                        border: Border.all(
                          color: selected == theme ? c.ac : c.ln,
                          width: selected == theme ? 2 : 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      theme.label,
                      style: AppTypography.sans(
                        size: 10,
                        color: selected == theme ? c.tx : c.mu,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Pressable(
            onTap: onCustom,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: customActive ? c.ac : c.ln,
                      width: customActive ? 2 : 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const SpendIcon('plus', size: 18),
                ),
                const SizedBox(height: 4),
                Text(
                  'Custom',
                  style: AppTypography.sans(
                    size: 10,
                    color: customActive ? c.tx : c.mu,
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

class _GradientSwatch extends StatelessWidget {
  const _GradientSwatch({
    required this.preset,
    required this.active,
    required this.onTap,
  });

  final CardGradientPreset preset;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [preset.top, preset.bottom],
          ),
          border: Border.all(color: active ? c.ac : c.ln, width: active ? 2 : 1),
        ),
      ),
    );
  }
}

class _HexField extends StatelessWidget {
  const _HexField({
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final color = _parseHex(controller.text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.c2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.ln),
      ),
      child: Row(
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: color ?? Colors.transparent,
              shape: BoxShape.circle,
              border: Border.all(color: c.ln),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: (_) => onChanged(),
              style: AppTypography.sans(size: 13, color: c.tx),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                hintText: label,
                hintStyle: AppTypography.sans(size: 12, color: c.mu),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final tint = danger ? c.co : c.tx;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.c2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.ln),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SpendIcon(icon, size: 15, color: tint),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.sans(size: 12, color: tint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
