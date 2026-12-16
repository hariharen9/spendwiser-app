import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/skin/spend_skin.dart';
import '../../core/utils/category_aliases.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/app_select.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/premium_sheet.dart';
import '../../core/widgets/pressable.dart';
import '../../data/models/subscription.dart';
import '../../data/models/transaction.dart';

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
    if (sub != null) {
      final recurring = ref
          .read(financeSnapshotProvider)
          .recurring
          .where((r) => r.id == sub.recurringId || r.id == sub.id)
          .firstOrNull;
      _accountId = sub.accountId ?? recurring?.accountId;
    }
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

  DateTime _addMonths(DateTime date, int months) {
    final totalMonths = date.year * 12 + (date.month - 1) + months;
    final year = totalMonths ~/ 12;
    final month = (totalMonths % 12) + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, date.day.clamp(1, lastDay));
  }

  DateTime _addYears(DateTime date, int years) {
    final day = date.day;
    final first = DateTime(date.year + years, date.month, 1);
    final lastDay = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, day.clamp(1, lastDay));
  }

  DateTime _nextCycleDate(DateTime from) =>
      _yearly ? _addYears(from, 1) : _addMonths(from, 1);

  Future<void> _openMarkPaid() async {
    final sub = widget.existing;
    if (sub == null) return;
    final paid = await showMarkSubscriptionPaidSheet(
      context,
      sub.copyWith(
        name: _name.text.trim().isEmpty ? sub.name : _name.text.trim(),
        price: _priceValue > 0 ? _priceValue : sub.price,
        category: _category,
        renewalDate: _renewal,
        frequency: _yearly
            ? RecurringFrequency.yearly
            : RecurringFrequency.monthly,
      ),
      initialAccountId: _accountId,
    );
    if (paid == true && mounted) {
      Navigator.of(context).pop();
    }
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
            accountId: _accountId,
            clearAccountId: _accountId == null,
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
    final snapshot = ref.watch(financeSnapshotProvider);
    final accounts = snapshot.accounts;
    final cards = snapshot.cards;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'subscriptions',
          title: _isEdit ? 'Edit subscription' : 'Add subscription',
          subtitle: _isEdit
              ? 'Update the price, renewal date or log a payment.'
              : 'Track a recurring charge and never overpay for one you forgot.',
          accent: c.ac,
        ),
        const SizedBox(height: 16),

        if (_isEdit) ...[
          _MarkPaidBanner(
            price: _priceValue > 0 ? _priceValue : widget.existing!.price,
            nextDate: _nextCycleDate(_renewal),
            onTap: _openMarkPaid,
          ),
          const SizedBox(height: 16),
        ],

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

        if (accounts.isNotEmpty || cards.isNotEmpty) ...[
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
              for (final card in cards)
                AppPill(
                  label: card.last4.isEmpty
                      ? card.name
                      : '${card.name} ••${card.last4}',
                  active: _accountId == card.id,
                  onTap: () => setState(() => _accountId = card.id),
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

Future<bool?> showMarkSubscriptionPaidSheet(
  BuildContext context,
  Subscription subscription, {
  String? initialAccountId,
}) {
  return showAppSheet<bool>(
    context,
    (_) => _MarkSubscriptionPaidSheet(
      subscription: subscription,
      initialAccountId: initialAccountId,
    ),
  );
}

class _MarkPaidBanner extends StatelessWidget {
  const _MarkPaidBanner({
    required this.price,
    required this.nextDate,
    required this.onTap,
  });

  final double price;
  final DateTime nextDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.ac.withValues(alpha: 0.16), c.c2],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.ac.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            IconTile(icon: 'check', color: c.ac, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mark cycle as paid',
                    style: AppTypography.sans(
                      size: 14,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Log ${rupee(price)} & move renewal to ${shortDate(nextDate)}',
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: c.ac,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Log',
                style: AppTypography.sans(
                  size: 12,
                  weight: FontWeight.w600,
                  color: c.aci,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarkSubscriptionPaidSheet extends ConsumerStatefulWidget {
  const _MarkSubscriptionPaidSheet({
    required this.subscription,
    this.initialAccountId,
  });

  final Subscription subscription;
  final String? initialAccountId;

  @override
  ConsumerState<_MarkSubscriptionPaidSheet> createState() =>
      _MarkSubscriptionPaidSheetState();
}

class _MarkSubscriptionPaidSheetState
    extends ConsumerState<_MarkSubscriptionPaidSheet> {
  late final TextEditingController _amount;
  late DateTime _paidDate;
  late bool _logToLedger;
  late String _source;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final sub = widget.subscription;
    _amount = TextEditingController(
      text: sub.price == sub.price.roundToDouble()
          ? sub.price.round().toString()
          : sub.price.toStringAsFixed(2),
    );
    _paidDate = dateOnly(DateTime.now());
    _logToLedger = true;

    final snapshot = ref.read(financeSnapshotProvider);
    final defaultAcc = ref.read(userProfileRepositoryProvider)?.defaultAccountId;
    final preferredId = widget.initialAccountId ?? defaultAcc;
    if (preferredId != null && snapshot.cards.any((c) => c.id == preferredId)) {
      _source = 'c:$preferredId';
    } else if (preferredId != null &&
        snapshot.accounts.any((a) => a.id == preferredId)) {
      _source = 'a:$preferredId';
    } else if (snapshot.accounts.isNotEmpty) {
      _source = 'a:${snapshot.accounts.first.id}';
    } else if (snapshot.cards.isNotEmpty) {
      _source = 'c:${snapshot.cards.first.id}';
    } else {
      _source = '';
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  DateTime _advanceRenewal(DateTime current) {
    final yearly = widget.subscription.frequency == RecurringFrequency.yearly;
    if (yearly) {
      final first = DateTime(current.year + 1, current.month, 1);
      final lastDay = DateTime(first.year, first.month + 1, 0).day;
      return DateTime(first.year, first.month, current.day.clamp(1, lastDay));
    }
    final totalMonths = current.year * 12 + (current.month - 1) + 1;
    final year = totalMonths ~/ 12;
    final month = (totalMonths % 12) + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, current.day.clamp(1, lastDay));
  }

  DateTime get _nextRenewal {
    final base = widget.subscription.renewalDate != null
        ? dateOnly(widget.subscription.renewalDate!)
        : _paidDate;
    var next = _advanceRenewal(base);
    final today = dateOnly(DateTime.now());
    while (!next.isAfter(today)) {
      next = _advanceRenewal(next);
    }
    return next;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _paidDate.isAfter(now) ? now : _paidDate,
      firstDate: DateTime(2020),
      lastDate: now,
      builder: (context, child) {
        final c = context.spend;
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: c.ac,
              surface: c.c1,
              onSurface: c.tx,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (picked != null) setState(() => _paidDate = dateOnly(picked));
  }

  Future<void> _confirm() async {
    if (_saving) return;
    final amount = double.tryParse(_amount.text.replaceAll(',', '')) ?? 0;
    if (_logToLedger && amount <= 0) {
      ref.read(toastProvider.notifier).show('Enter a valid amount');
      return;
    }
    setState(() => _saving = true);

    final sub = widget.subscription;
    final nextDate = _nextRenewal;
    try {
      if (_logToLedger) {
        final categories = ref.read(settingsProvider).categories.keys;
        final category = resolveCategoryName(sub.category, categories);
        final isCard = _source.startsWith('c:');
        final sourceId = _source.length > 2 ? _source.substring(2) : null;

        await ref.read(transactionRepositoryProvider).addTransaction(
          TransactionDraft(
            merchant: sub.name,
            category: category,
            amount: -amount,
            date: DateTime(_paidDate.year, _paidDate.month, _paidDate.day, 12),
            addedAt: DateTime.now(),
            accountId: isCard ? null : sourceId,
            cardId: isCard ? sourceId : null,
            note: 'Subscription renewal',
          ),
        );
      }

      await ref.read(subscriptionRepositoryProvider).updateSubscription(
        sub.copyWith(
          renewsInDays: _daysUntil(nextDate),
          renewalDate: nextDate,
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _saving = false);
      ref.read(toastProvider.notifier).show('Could not update subscription: $error');
      return;
    }

    if (!mounted) return;
    Navigator.of(context).pop(true);
    ref.read(toastProvider.notifier).show(
      _logToLedger
          ? 'Logged ${sub.name} ${rupee(amount)} · next ${shortDate(nextDate)}'
          : '${sub.name} marked paid · next ${shortDate(nextDate)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final today = dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final dueDate = widget.subscription.renewalDate != null
        ? dateOnly(widget.subscription.renewalDate!)
        : null;

    final sources = <AppSelectOption<String>>[
      for (final account in snapshot.accounts)
        AppSelectOption(
          'a:${account.id}',
          '${account.name} (${rupee(account.balance)})',
        ),
      for (final card in snapshot.cards)
        AppSelectOption(
          'c:${card.id}',
          '${card.name} (${rupee(card.outstanding)} due)',
        ),
      if (snapshot.accounts.isEmpty && snapshot.cards.isEmpty)
        const AppSelectOption('', 'No account'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'check',
          title: 'Mark ${widget.subscription.name} paid',
          subtitle: 'Record this cycle and advance the next renewal date.',
          accent: c.ac,
        ),
        const SizedBox(height: 16),

        PremiumToggleRow(
          title: 'Log transaction to ledger',
          subtitle: _logToLedger
              ? 'Creates an expense entry and updates account balance'
              : 'Only advances the renewal date (already logged)',
          value: _logToLedger,
          onChanged: (value) => setState(() => _logToLedger = value),
        ),
        const SizedBox(height: 12),

        if (_logToLedger) ...[
          const PremiumLabel('Amount paid', requiredField: true),
          PremiumField(
            controller: _amount,
            hint: '0',
            number: true,
            large: true,
            prefix: '₹ ',
          ),
          const SizedBox(height: 14),

          const PremiumLabel('Paid on'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AppPill(
                label: 'Today',
                active: _sameDay(_paidDate, today),
                onTap: () => setState(() => _paidDate = today),
              ),
              AppPill(
                label: 'Yesterday',
                active: _sameDay(_paidDate, yesterday),
                onTap: () => setState(() => _paidDate = yesterday),
              ),
              if (dueDate != null &&
                  !dueDate.isAfter(today) &&
                  !_sameDay(dueDate, today) &&
                  !_sameDay(dueDate, yesterday))
                AppPill(
                  label: 'Due date (${shortDate(dueDate)})',
                  active: _sameDay(_paidDate, dueDate),
                  onTap: () => setState(() => _paidDate = dueDate),
                ),
              AppPill(
                label: shortDate(_paidDate),
                active: false,
                onTap: _pickDate,
              ),
            ],
          ),
          const SizedBox(height: 14),

          const PremiumLabel('Paid from'),
          AppSelect<String>(
            value: _source,
            hint: 'Choose account or card',
            options: sources,
            onChanged: (value) => setState(() => _source = value ?? ''),
          ),
          const SizedBox(height: 14),
        ],

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.c2,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.ln),
          ),
          child: Row(
            children: [
              SpendIcon('calendar', size: 16, color: c.ac),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Next renewal moves to ${shortDate(_nextRenewal)}',
                  style: AppTypography.sans(size: 13, color: c.tx),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        PrimaryButton(
          label: _saving
              ? 'Saving…'
              : _logToLedger
              ? 'Log payment & renew'
              : 'Mark as paid',
          onTap: _confirm,
        ),
      ],
    );
  }
}

class _SubscriptionSheetHost extends StatelessWidget {
  const _SubscriptionSheetHost({required this.form});

  final Widget form;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
        decoration: BoxDecoration(
          color: c.c1,
          borderRadius: BorderRadius.vertical(top: Radius.circular(s.sheetRadius)),
          border: s.isNeobrutalism
              ? Border(
                  top: BorderSide(color: s.border, width: s.borderWidth),
                  left: BorderSide(color: s.border, width: s.borderWidth),
                  right: BorderSide(color: s.border, width: s.borderWidth),
                )
              : Border(top: BorderSide(color: c.ln)),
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
                    width: s.isNeobrutalism ? 48 : 40,
                    height: s.isNeobrutalism ? 5 : 4,
                    decoration: BoxDecoration(
                      color: s.isNeobrutalism ? s.border : c.c2,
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
