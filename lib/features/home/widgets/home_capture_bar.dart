part of '../home_screen.dart';

class _CaptureBar extends ConsumerStatefulWidget {
  const _CaptureBar({required this.snapshot});

  final FinanceSnapshot snapshot;

  @override
  ConsumerState<_CaptureBar> createState() => _CaptureBarState();
}

class _CaptureBarState extends ConsumerState<_CaptureBar> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final input = _controller.text.trim();
    if (input.isEmpty) return;

    final snapshot = ref.read(financeSnapshotProvider);
    final shortcutMatch = matchShortcut(input, snapshot.shortcuts);
    if (shortcutMatch != null) {
      final shortcut = shortcutMatch.shortcut;
      final amount = shortcutMatch.amount;
      final isCard =
          shortcut.accountId != null &&
          snapshot.cards.any((card) => card.id == shortcut.accountId);
      final category = resolveCategoryName(
        shortcut.category,
        ref.read(settingsProvider).categories.keys,
      );
      final defaultAccountId = ref
          .read(userProfileRepositoryProvider)
          ?.defaultAccountId;
      await ref
          .read(transactionRepositoryProvider)
          .addTransaction(
            TransactionDraft(
              merchant: shortcut.name,
              category: category,
              amount: shortcut.isIncome ? amount : -amount,
              date: DateTime.now(),
              addedAt: DateTime.now(),
              accountId: isCard
                  ? null
                  : (shortcut.accountId ?? defaultAccountId),
              cardId: isCard ? shortcut.accountId : null,
            ),
          );
      _controller.clear();
      ref
          .read(toastProvider.notifier)
          .show('Logged ${shortcut.name} ${rupee(amount)}');
      return;
    }

    final parsed = CaptureParser.parse(input);
    if (parsed == null) {
      ref
          .read(toastProvider.notifier)
          .show('Add an amount, e.g. “chai 40” or “uber 280”');
      return;
    }

    final learned = _learn(parsed.merchant, snapshot);
    final learnedCategory =
        learned.category == 'Income' || learned.category == 'Transfer'
        ? null
        : learned.category;
    final category = resolveCategoryName(
      parsed.isIncome
          ? 'Income'
          : (parsed.categoryDetected
                ? parsed.category
                : (learnedCategory ?? 'Other')),
      ref.read(settingsProvider).categories.keys,
    );

    _controller.clear();
    await showAddTransactionSheet(
      context,
      merchant: parsed.merchant,
      amount: parsed.amount,
      category: category,
      accountId: learned.accountId,
      cardId: learned.cardId,
    );
  }

  String _normalizeMerchant(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  ({String? category, String? accountId, String? cardId}) _learn(
    String merchant,
    FinanceSnapshot snapshot,
  ) {
    final key = _normalizeMerchant(merchant);
    Transaction? recent;
    for (final transaction in snapshot.transactions) {
      if (_normalizeMerchant(transaction.merchant) == key &&
          (recent == null || transaction.date.isAfter(recent.date))) {
        recent = transaction;
      }
    }

    final defaultAccountId = ref
        .read(userProfileRepositoryProvider)
        ?.defaultAccountId;
    if (defaultAccountId != null &&
        snapshot.accounts.any((account) => account.id == defaultAccountId)) {
      return (
        category: recent?.category,
        accountId: defaultAccountId,
        cardId: null,
      );
    }
    final recentCard = recent?.cardId;
    if (recentCard != null) {
      return (category: recent?.category, accountId: null, cardId: recentCard);
    }
    final recentAccount = recent?.accountId;
    if (recentAccount != null &&
        snapshot.accounts.any((account) => account.id == recentAccount)) {
      return (
        category: recent?.category,
        accountId: recentAccount,
        cardId: null,
      );
    }
    return (
      category: recent?.category,
      accountId: snapshot.accounts.isEmpty ? null : snapshot.accounts.first.id,
      cardId: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    return Container(
      height: 50,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.only(left: 16, right: 6),
      decoration: BoxDecoration(
        color: c.c1,
        borderRadius: BorderRadius.circular(s.isNeobrutalism ? s.cardRadius : 18),
        border: Border.all(
          color: s.isNeobrutalism ? s.border : c.ln,
          width: s.borderWidth,
        ),
        gradient: s.useGradients && c.dark ? c.cardGradient : null,
        boxShadow: s.isNeobrutalism ? s.cardShadow : null,
      ),
      alignment: Alignment.center,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              textAlignVertical: TextAlignVertical.center,
              style: AppTypography.sans(size: 14, color: c.tx),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                hintText: 'Type “chai 40” or “uber 280”…',
                hintStyle: AppTypography.sans(size: 14, color: c.mu),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundIconButton(icon: 'mic', onTap: () => _showVoice(context)),
          const SizedBox(width: 8),
          _RoundIconButton(icon: 'scan', onTap: () => _showScan(context)),
          const SizedBox(width: 8),
          Pressable(
            onTap: _submit,
            scale: 0.92,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: c.ac,
                borderRadius: BorderRadius.circular(13),
                border: context.skin.isNeobrutalism
                    ? Border.all(
                        color: context.skin.border,
                        width: context.skin.thinBorderWidth,
                      )
                    : null,
              ),
              alignment: Alignment.center,
              child: Text(
                '↵',
                style: AppTypography.sans(
                  size: 18,
                  color: c.aci,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap});

  final String icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      scale: 0.92,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: c.c2,
          borderRadius: BorderRadius.circular(13),
          border: context.skin.isNeobrutalism
              ? Border.all(
                  color: context.skin.border,
                  width: context.skin.thinBorderWidth,
                )
              : null,
        ),
        alignment: Alignment.center,
        child: SpendIcon(icon, size: 18, color: c.tx),
      ),
    );
  }
}

void _showVoice(BuildContext context) {
  showVoiceCaptureSheet(context);
}

void _showScan(BuildContext context) {
  showReceiptScannerSheet(context);
}

