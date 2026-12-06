import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/premium_sheet.dart';
import '../../data/models/subscription.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Shared helpers
// ═══════════════════════════════════════════════════════════════════════════

const subscriptionCategories = <String>[
  'Entertainment',
  'Cloud',
  'Utilities',
  'Fitness',
  'Education',
  'Bills',
  'Other',
];

const _presets = <({String name, double price, String category})>[
  (name: 'Netflix', price: 649, category: 'Entertainment'),
  (name: 'Spotify', price: 119, category: 'Entertainment'),
  (name: 'YouTube Premium', price: 149, category: 'Entertainment'),
  (name: 'Amazon Prime', price: 299, category: 'Entertainment'),
  (name: 'ChatGPT Plus', price: 1999, category: 'Cloud'),
  (name: 'iCloud+', price: 219, category: 'Cloud'),
  (name: 'Google One', price: 130, category: 'Cloud'),
  (name: 'Disney+ Hotstar', price: 299, category: 'Entertainment'),
  (name: 'Gym / Fitness', price: 1500, category: 'Fitness'),
  (name: 'GitHub Copilot', price: 850, category: 'Cloud'),
];

DateTime _renewalStart({DateTime? from, int? days}) {
  final today = dateOnly(DateTime.now());
  if (from != null) return dateOnly(from);
  return today.add(Duration(days: math.max(0, days ?? 30)));
}

int _daysUntil(DateTime date) =>
    math.max(0, dateOnly(date).difference(dateOnly(DateTime.now())).inDays);

String _renewalLabel(DateTime date) {
  final days = _daysUntil(date);
  if (days == 0) return 'Renews today';
  if (days == 1) return 'Renews tomorrow';
  return 'Renews in $days days · ${shortDate(date)}';
}

Future<DateTime?> pickRenewalDate(BuildContext context, DateTime current) {
  final c = context.spend;
  final now = dateOnly(DateTime.now());
  final first = now.subtract(const Duration(days: 365));
  final initial = current.isBefore(now) ? now : current;
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first,
    lastDate: now.add(const Duration(days: 3650)),
    builder: (context, child) => Theme(
      data: Theme.of(context).copyWith(
        colorScheme: ColorScheme.dark(
          primary: c.ac,
          onPrimary: c.aci,
          surface: c.c1,
          onSurface: c.tx,
        ),
      ),
      child: child!,
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════
// Shell used by both add and edit
// ═══════════════════════════════════════════════════════════════════════════

class _SubscriptionForm extends ConsumerStatefulWidget {
  const _SubscriptionForm({this.existing});

  final Subscription? existing;

  @override
  ConsumerState<_SubscriptionForm> createState() => _SubscriptionFormState();
}

class _SubscriptionFormState extends ConsumerState<_SubscriptionForm> {
  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _note;
  late DateTime _renewal;
  late String _category;
  late bool _active;
  late bool _yearly;
  String? _accountId;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final sub = widget.existing;
    _name = TextEditingController(text: sub?.name ?? '');
    _price = TextEditingController(
      text: sub == null ? '' : sub.price.round().toString(),
    );
    _note = TextEditingController(text: sub?.note ?? '');
    _renewal = _renewalStart(
      from: sub?.renewalDate,
      days: sub?.renewsInDays ?? 30,
    );
    _category = (sub?.category.isNotEmpty ?? false)
        ? sub!.category
        : 'Entertainment';
    _active = sub?.active ?? true;
    _yearly = sub?.frequency == RecurringFrequency.yearly;
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _priceValue => double.tryParse(_price.text) ?? 0;

  double get _monthlyEquivalent => _yearly ? _priceValue / 12 : _priceValue;

  DateTime _addYears(DateTime date, int years) {
    final day = date.day;
    final first = DateTime(date.year + years, date.month, 1);
    final lastDay = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, day.clamp(1, lastDay));
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      ref.read(toastProvider.notifier).show('Enter a subscription name');
      return;
    }
    if (_priceValue <= 0) {
      ref.read(toastProvider.notifier).show('Enter a valid price');
      return;
    }
    _saving = true;
    final repo = ref.read(subscriptionRepositoryProvider);
    final frequency = _yearly
        ? RecurringFrequency.yearly
        : RecurringFrequency.monthly;
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    try {
      final existing = widget.existing;
      if (existing == null) {
        await repo.addSubscription(
          name: name,
          // The real per-period amount — monthly equivalent is display only.
          price: _priceValue,
          renewsInDays: _daysUntil(_renewal),
          renewalDate: _renewal,
          category: _category,
          note: note,
          accountId: _accountId,
          frequency: frequency,
        );
      } else {
        await repo.updateSubscription(
          existing.copyWith(
            name: name,
            price: _priceValue,
            renewsInDays: _daysUntil(_renewal),
            renewalDate: _renewal,
            category: _category,
            note: note,
            active: _active,
            frequency: frequency,
          ),
        );
      }
    } catch (error) {
      _saving = false;
      ref
          .read(toastProvider.notifier)
          .show('Could not save the subscription: $error');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show(
      widget.existing == null
          ? 'Subscription added — renews ${shortDate(_renewal)}'
          : 'Subscription updated',
    );
  }

  Future<void> _delete() async {
    final sub = widget.existing;
    if (sub == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final c = context.spend;
        return AlertDialog(
          backgroundColor: c.c1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(
            'Cancel ${sub.name}?',
            style: AppTypography.serif(size: 22, color: c.tx),
          ),
          content: Text(
            'This removes the subscription and its recurring rule, so it will '
            'no longer count towards your monthly bills.',
            style: AppTypography.sans(size: 13, color: c.mu, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'Keep it',
                style: AppTypography.sans(size: 14, color: c.mu),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                'Cancel subscription',
                style: AppTypography.sans(
                  size: 14,
                  color: c.co,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    try {
      await ref.read(subscriptionRepositoryProvider).removeSubscription(sub.id);
    } catch (error) {
      ref
          .read(toastProvider.notifier)
          .show('Could not delete the subscription: $error');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Subscription deleted');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final accounts = ref.watch(financeSnapshotProvider).accounts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'subscriptions',
          title: _isEdit ? 'Edit subscription' : 'Add subscription',
          subtitle: _isEdit
              ? 'Update the price, renewal date or pause it.'
              : 'Track a recurring charge and never overpay for one you forgot.',
          accent: c.ac,
        ),
        const SizedBox(height: 16),

        if (!_isEdit) ...[
          const PremiumLabel('Popular picks'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in _presets)
                AppPill(
                  label: preset.name,
                  onTap: () => setState(() {
                    _name.text = preset.name;
                    if (_price.text.isEmpty) {
                      _price.text = preset.price.round().toString();
                    }
                    _category = preset.category;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],

        const PremiumLabel('Name', requiredField: true),
        PremiumField(
          controller: _name,
          hint: 'e.g. Netflix',
          icon: 'subscriptions',
          capitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),

        const PremiumLabel('Billing cycle'),
        Row(
          children: [
            Expanded(
              child: _CycleChip(
                label: 'Monthly',
                active: !_yearly,
                onTap: () => setState(() => _yearly = false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CycleChip(
                label: 'Yearly',
                active: _yearly,
                onTap: () => setState(() => _yearly = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        PremiumLabel(_yearly ? 'Price per year' : 'Price per month', requiredField: true),
        PremiumField(
          controller: _price,
          hint: '0',
          number: true,
          large: true,
          prefix: '₹ ',
          onChanged: (_) => setState(() {}),
        ),
        if (_yearly && _priceValue > 0) ...[
          const SizedBox(height: 6),
          Text(
            'About ${rupee(_monthlyEquivalent)} / month — this is how it counts '
            'towards your monthly total.',
            style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
          ),
        ],
        const SizedBox(height: 14),

        const PremiumLabel('Next renewal date'),
        _RenewalPicker(
          date: _renewal,
          onPick: () async {
            final picked = await pickRenewalDate(context, _renewal);
            if (picked != null) setState(() => _renewal = picked);
          },
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final d in const [3, 7, 14, 30])
              AppPill(
                label: '$d days',
                active: _daysUntil(_renewal) == d,
                onTap: () => setState(
                  () => _renewal = DateTime.now().add(Duration(days: d)),
                ),
              ),
            AppPill(
              label: _yearly ? '1 year' : '1 month',
              active: false,
              onTap: () => setState(
                () => _renewal = _yearly
                    ? _addYears(dateOnly(DateTime.now()), 1)
                    : DateTime(
                        DateTime.now().year,
                        DateTime.now().month + 1,
                        DateTime.now().day,
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        const PremiumLabel('Category'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final cat in subscriptionCategories)
              AppPill(
                label: cat,
                active: _category == cat,
                onTap: () => setState(() => _category = cat),
              ),
          ],
        ),
        const SizedBox(height: 14),

        if (accounts.isNotEmpty) ...[
          const PremiumLabel('Paid from (optional)'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AppPill(
                label: 'Default',
                active: _accountId == null,
                onTap: () => setState(() => _accountId = null),
              ),
              for (final acc in accounts)
                AppPill(
                  label: acc.name,
                  active: _accountId == acc.id,
                  onTap: () => setState(() => _accountId = acc.id),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],

        const PremiumLabel('Note (optional)'),
        PremiumField(
          controller: _note,
          hint: 'e.g. family plan, cancel before renewal',
          onChanged: (_) => setState(() {}),
        ),

        if (_isEdit) ...[
          const SizedBox(height: 8),
          PremiumToggleRow(
            title: 'Active',
            subtitle: _active
                ? 'Counts towards your monthly total'
                : 'Paused — hidden from totals and reminders',
            value: _active,
            onChanged: (value) => setState(() => _active = value),
          ),
        ],

        const SizedBox(height: 14),
        _ForecastCard(
          name: _name.text.trim(),
          monthly: _monthlyEquivalent,
          yearly: _monthlyEquivalent * 12,
          renewal: _renewal,
          yearlyPlan: _yearly,
        ),
        const SizedBox(height: 16),

        PrimaryButton(
          label: _isEdit ? 'Save changes' : 'Add subscription',
          onTap: _save,
        ),
        if (_isEdit)
          AppButton(
            label: 'Cancel subscription',
            color: c.co,
            centered: true,
            onTap: _delete,
          ),
      ],
    );
  }
}

class _CycleChip extends StatelessWidget {
  const _CycleChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? c.ac : c.c2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? c.ac : c.ln),
        ),
        child: Text(
          label,
          style: AppTypography.sans(
            size: 13,
            color: active ? c.aci : c.tx,
            weight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _RenewalPicker extends StatelessWidget {
  const _RenewalPicker({required this.date, required this.onPick});

  final DateTime date;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return GestureDetector(
      onTap: onPick,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.c2,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.ln),
        ),
        child: Row(
          children: [
            SpendIcon('calendar', size: 18, color: c.ac),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortDate(date),
                    style: AppTypography.sans(
                      size: 14,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  Text(
                    _renewalLabel(date),
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ),
            ),
            Text(
              'Change',
              style: AppTypography.sans(size: 11, color: c.ac),
            ),
          ],
        ),
      ),
    );
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({
    required this.name,
    required this.monthly,
    required this.yearly,
    required this.renewal,
    required this.yearlyPlan,
  });

  final String name;
  final double monthly;
  final double yearly;
  final DateTime renewal;
  final bool yearlyPlan;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.ac.withValues(alpha: 0.14), c.c1],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.ac.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          IconTile(icon: 'subscriptions', color: c.ac, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Your subscription' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sans(size: 13, color: c.mu),
                ),
                const SizedBox(height: 2),
                MoneyText(
                  '${rupee(monthly)} / mo',
                  style: AppTypography.serif(size: 26, color: c.tx),
                ),
                Text(
                  '${rupee(yearly)} / year · ${_renewalLabel(renewal)}',
                  style: AppTypography.sans(size: 11, color: c.mu),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Public entry points used by the screen.
Future<void> showAddSubscriptionSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _SubscriptionSheetHost(form: _SubscriptionForm()),
  );
}

Future<void> showEditSubscriptionSheet(
  BuildContext context,
  Subscription subscription,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SubscriptionSheetHost(
      form: _SubscriptionForm(existing: subscription),
    ),
  );
}

class _SubscriptionSheetHost extends StatelessWidget {
  const _SubscriptionSheetHost({required this.form});

  final Widget form;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
        decoration: BoxDecoration(
          color: c.c1,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          border: Border(top: BorderSide(color: c.ln)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.c2,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                form,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
