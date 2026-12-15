import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:hive/hive.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/state/auth_provider.dart';
import '../../core/state/providers.dart';
import '../../core/state/sms_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/skin/app_skin.dart';
import '../../core/theme/skin/spend_skin.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/app_toggle.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/field_label.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/profile_avatar.dart';
import '../../core/widgets/section_caption.dart';
import '../../core/widgets/segmented_control.dart';
import '../../data/models/app_settings.dart';
import '../../data/services/notifications_service.dart';
import '../../data/sms/sms_inbox.dart';
import '../../data/services/backup_service.dart';
import '../home/customize_home_sheet.dart';
import '../insights/services/ask_ai_client.dart';
import 'sheets/categories_sheet.dart';
import 'sheets/navbar_sheet.dart';
import 'sheets/pin_sheet.dart';
import 'sheets/tags_sheet.dart';
import '../sms/sms_settings_sheet.dart';
import 'delete_account_sheet.dart';
import 'shortcuts_sheet.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({
    super.key,
    required this.onLock,
    required this.onReset,
    required this.onReplayWelcome,
  });

  final VoidCallback onLock;
  final VoidCallback onReset;
  final VoidCallback onReplayWelcome;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _range = 'm';
  List<List<String>> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  void _loadHistory() {
    try {
      if (Hive.isBoxOpen('settings')) {
        final raw = Hive.box('settings').get('backupHistoryJson') as String?;
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw) as List;
          _history = decoded
              .map((e) => (e as List).map((v) => v as String).toList())
              .toList();
          return;
        }
      }
    } catch (_) {}
    _history = [
      ['No backups yet', 'Create one below'],
    ];
  }

  void _logHistory(String label) {
    final now = DateTime.now();
    final stamp =
        '${now.day}/${now.month}/${now.year} · ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    setState(() {
      _history.removeWhere((h) => h[0] == 'No backups yet');
      _history.insert(0, [label, stamp]);
      if (_history.length > 20) _history.length = 20;
    });
    try {
      if (Hive.isBoxOpen('settings')) {
        Hive.box('settings').put('backupHistoryJson', jsonEncode(_history));
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final settings = ref.watch(settingsProvider);
    final security = ref.watch(securityProvider);
    final snapshot = ref.watch(financeSnapshotProvider);
    final user = ref.watch(authStateProvider).value;
    final email = user?.email ?? 'Signed in';
    final photoUrl = user?.photoURL;
    final pendingSms = ref.watch(smsReviewProvider).length;
    final defaultAccountId = ref
        .watch(userProfileRepositoryProvider)
        ?.defaultAccountId;
    String? defaultAccountName;
    if (defaultAccountId != null) {
      for (final account in snapshot.accounts) {
        if (account.id == defaultAccountId) {
          defaultAccountName = account.name;
          break;
        }
      }
    }
    final categoryCount = settings.categories.keys
        .where((category) => category != 'Transfer')
        .length;
    final notificationsOn = [
      settings.billReminders,
      settings.budgetAlerts,
      settings.dailyReminder,
      settings.weeklyDigest,
    ].where((enabled) => enabled).length;
    final lastBackup = _history.isEmpty || _history.first[0] == 'No backups yet'
        ? null
        : _history.first;
    final backupCount = _history
        .where((entry) => entry[0] != 'No backups yet')
        .length;

    return ScreenScroll(
      children: [
        const PageHeader(
          title: 'Settings',
          subtitle: 'Your account, money and privacy',
          bottom: 16,
        ),
        AppCard(
          onTap: () => _editProfile(context, settings),
          child: Row(
            children: [
              ProfileAvatar(
                photoUrl: photoUrl,
                size: 52,
                fallback: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: c.ac,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    settings.initials,
                    style: AppTypography.sans(
                      size: 18,
                      color: c.aci,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      settings.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sans(
                        size: 15,
                        color: c.tx,
                        weight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sans(size: 12, color: c.mu),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('Edit', style: AppTypography.sans(size: 12, color: c.ac)),
              const SizedBox(width: 4),
              SpendIcon('chevronRight', size: 16, color: c.mu),
            ],
          ),
        ),
        SettingsSectionHeader(
          icon: 'eye',
          title: 'Appearance',
          subtitle: 'Theme, accent and typeface',
        ),
        SettingsCard(
          children: [
            SettingBlock(
              title: 'Skin',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!settings.mixAndMatchSkins) ...[
                    Row(
                      children: [
                        for (var i = 0; i < AppSkinId.values.length; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: _SkinOptionTile(
                              skin: AppSkinId.values[i],
                              selected: settings.skin == AppSkinId.values[i],
                              onTap: () {
                                Haptics.medium();
                                ref
                                    .read(settingsProvider.notifier)
                                    .patch(skin: AppSkinId.values[i]);
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mix & match by theme',
                              style: AppTypography.sans(
                                size: 13,
                                color: c.tx,
                                weight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Use a different skin for Light and Dark mode',
                              style: AppTypography.sans(size: 11, color: c.mu),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      AppToggle(
                        value: settings.mixAndMatchSkins,
                        onChanged: (value) {
                          Haptics.light();
                          ref
                              .read(settingsProvider.notifier)
                              .patch(mixAndMatchSkins: value);
                        },
                      ),
                    ],
                  ),
                  if (settings.mixAndMatchSkins) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Light mode skin',
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                    const SizedBox(height: 6),
                    SegmentedControl<AppSkinId>(
                      margin: EdgeInsets.zero,
                      height: 36,
                      options: [
                        for (final s in AppSkinId.values)
                          SegmentedOption(s, s.label),
                      ],
                      selected: settings.lightSkin,
                      onChanged: (value) {
                        Haptics.medium();
                        ref
                            .read(settingsProvider.notifier)
                            .patch(lightSkin: value);
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Dark mode skin',
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                    const SizedBox(height: 6),
                    SegmentedControl<AppSkinId>(
                      margin: EdgeInsets.zero,
                      height: 36,
                      options: [
                        for (final s in AppSkinId.values)
                          SegmentedOption(s, s.label),
                      ],
                      selected: settings.darkSkin,
                      onChanged: (value) {
                        Haptics.medium();
                        ref
                            .read(settingsProvider.notifier)
                            .patch(darkSkin: value);
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SettingsDivider(),
            SettingBlock(
              title: 'Theme',
              child: SegmentedControl<AppThemeMode>(
                margin: EdgeInsets.zero,
                options: const [
                  SegmentedOption(AppThemeMode.dark, 'Dark'),
                  SegmentedOption(AppThemeMode.light, 'Light'),
                ],
                selected: settings.theme,
                onChanged: (value) =>
                    ref.read(settingsProvider.notifier).patch(theme: value),
              ),
            ),
            const SettingsDivider(),
            SettingBlock(
              title: 'Accent colour',
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final accent in AppColors.accents)
                    AccentDot(
                      color: accent,
                      selected: settings.accent == accent,
                      onTap: () {
                        Haptics.light();
                        ref
                            .read(settingsProvider.notifier)
                            .patch(accent: accent);
                      },
                    ),
                ],
              ),
            ),
            const SettingsDivider(),
            SettingBlock(
              title: 'Typeface',
              child: SegmentedControl<AppFontMode>(
                margin: EdgeInsets.zero,
                options: [
                  SegmentedOption(
                    AppFontMode.dmSans,
                    settings.effectiveSkin == AppSkinId.neobrutalism
                        ? 'Bricolage'
                        : 'DM Sans',
                  ),
                  const SegmentedOption(AppFontMode.serif, 'Serif'),
                  const SegmentedOption(AppFontMode.mono, 'Mono'),
                ],
                selected: settings.font,
                onChanged: (value) =>
                    ref.read(settingsProvider.notifier).patch(font: value),
              ),
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'grid',
          title: 'Navigation',
          subtitle: 'Choose how you move around',
        ),
        SettingsCard(
          children: [
            SettingBlock(
              title: 'Navigation style',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedControl<AppNavigationMode>(
                    margin: EdgeInsets.zero,
                    options: const [
                      SegmentedOption(AppNavigationMode.orb, 'Orb'),
                      SegmentedOption(AppNavigationMode.navbar, 'Nav bar'),
                    ],
                    selected: settings.navigation,
                    onChanged: (value) {
                      Haptics.light();
                      ref
                          .read(settingsProvider.notifier)
                          .patch(navigation: value);
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    settings.navigation == AppNavigationMode.orb
                        ? 'Tap the orb for all modules. Hold and slide for the radial menu.'
                        : '${settings.navbarLeft.length + 1 + settings.navbarRight.length} tabs with Apps in the center.',
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ),
            ),
            if (settings.navigation == AppNavigationMode.navbar)
              SettingsRow(
                icon: 'grid',
                title: 'Customize nav bar',
                subtitle: [
                  ...settings.navbarLeft.map((m) => m.label),
                  'Apps',
                  ...settings.navbarRight.map((m) => m.label),
                ].join(' · '),
                trailing: SpendIcon('chevronRight', size: 16, color: c.mu),
                onTap: () => showAppSheet<void>(
                  context,
                  (_) => const NavbarCustomizeSheet(),
                ),
              ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'settings',
          title: 'Preferences',
          subtitle: 'How the app behaves',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'eyeOff',
              title: 'Hide balances',
              subtitle: 'Blur amounts across the app',
              trailing: AppToggle(
                value: settings.hideBalances,
                onChanged: (value) => ref
                    .read(settingsProvider.notifier)
                    .patch(hideBalances: value),
              ),
            ),
            SettingsRow(
              icon: 'sparkle',
              title: 'Haptics',
              subtitle: 'Vibrate on taps and actions',
              trailing: AppToggle(
                value: settings.haptics,
                onChanged: (value) =>
                    ref.read(settingsProvider.notifier).patch(haptics: value),
              ),
            ),
            SettingsRow(
              icon: 'home',
              title: 'Customize Home',
              subtitle: 'Reorder or hide Home widgets',
              onTap: () => showCustomizeHomeSheet(context),
              last: true,
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'calendar',
          title: 'Notifications',
          subtitle: 'Reminders and weekly summaries',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'calendar',
              title: 'Reminder schedule',
              subtitle: notificationsOn == 0
                  ? 'All reminders are off'
                  : '$notificationsOn of 4 on${settings.dailyReminder ? ' · daily at ${settings.reminderLabel}' : ''}',
              trailing: AppPill(
                label: notificationsOn == 0 ? 'Off' : 'On',
                active: notificationsOn > 0,
              ),
              onTap: () => _showNotifications(context),
              last: true,
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'budget',
          title: 'Money',
          subtitle: 'Default account, categories and tags',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'accounts',
              title: 'Default account',
              subtitle: defaultAccountName ?? 'Automatic',
              onTap: () => _showDefaultAccount(context),
            ),
            SettingsRow(
              icon: 'budget',
              title: 'Categories',
              subtitle:
                  '$categoryCount categories · reorder, rename and recolour',
              onTap: () => _showCategories(context),
            ),
            SettingsRow(
              icon: 'receipt',
              title: 'Tags',
              subtitle: snapshot.tags.isEmpty
                  ? 'No tags yet'
                  : '${snapshot.tags.length} tags',
              onTap: () => _showTags(context),
            ),
            SettingsRow(
              icon: 'tools',
              title: 'Shortcuts',
              subtitle: '${snapshot.shortcuts.length} quick actions',
              onTap: () => showShortcutsSheet(context),
              last: true,
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'sparkle',
          title: 'Automation',
          subtitle: 'Bank SMS capture',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'receipt',
              title: 'Bank SMS capture',
              subtitle: settings.smsCaptureEnabled
                  ? (pendingSms == 0
                        ? 'On · parse bank messages on this phone'
                        : 'On · $pendingSms message${pendingSms == 1 ? '' : 's'} waiting for review')
                  : pendingSms == 0
                  ? 'Off · no bank messages will be captured'
                  : 'Off · $pendingSms message${pendingSms == 1 ? '' : 's'} still waiting for review',
              trailing: AppToggle(
                value: settings.smsCaptureEnabled,
                onChanged: _setSmsEnabled,
              ),
              onTap: () => _showSms(context),
              last: true,
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'sparkle',
          title: 'Ask Spendwiser AI',
          subtitle: 'Optional BYOK · works offline without a key',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'sparkle',
              title: 'AI provider (BYOK)',
              subtitle: settings.hasAiKey
                  ? '${settings.aiProvider.label} · ${settings.effectiveAiModel}'
                  : 'Local engine only · add free Gemini or OpenRouter key',
              trailing: AppPill(
                label: settings.hasAiKey ? settings.aiProvider.label : 'Local',
                active: settings.hasAiKey,
              ),
              onTap: () => _showAiSettings(context, settings),
              last: true,
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'lock',
          title: 'Security',
          subtitle: 'App lock and biometrics',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'lock',
              title: 'App lock',
              subtitle: security.hasPin
                  ? '${security.biometricsEnabled ? 'PIN + biometrics' : 'PIN'} · ${_autoLockLabel(security.autoLockMinutes)}'
                  : 'Off',
              trailing: AppPill(
                label: security.isLockEnabled ? 'On' : 'Off',
                active: security.isLockEnabled,
              ),
              onTap: () => _showPinVault(context),
            ),
            SettingsRow(
              icon: 'faceId',
              title: 'Lock now',
              subtitle: security.isLockEnabled
                  ? 'Require authentication immediately'
                  : 'Set up an app PIN first',
              onTap: () {
                if (!security.isLockEnabled) {
                  _showPinVault(context);
                  return;
                }
                ref.read(securityProvider.notifier).lock();
                widget.onLock();
              },
              last: true,
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'vault',
          title: 'Data & backup',
          subtitle: 'Cloud sync, exports and recovery',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'vault',
              title: 'Cloud sync',
              subtitle: email,
              trailing: const AppPill(label: 'Cloud', active: true),
            ),
            SettingsRow(
              icon: 'download',
              title: 'Export data',
              subtitle: 'CSV, PDF, XLSX or full JSON',
              onTap: () => _showExport(context),
            ),
            SettingsRow(
              icon: 'upload',
              title: 'Backup & restore',
              subtitle: lastBackup == null
                  ? 'Create a full JSON backup'
                  : 'Last backup ${lastBackup[1]}',
              onTap: () => _showBackup(context),
            ),
            SettingsRow(
              icon: 'receipt',
              title: 'Backup history',
              subtitle: backupCount == 0
                  ? 'No backups yet'
                  : '$backupCount saved backup${backupCount == 1 ? '' : 's'}',
              onTap: () => _showHistory(context),
            ),
            SettingsRow(
              icon: 'sparkle',
              title: snapshot.hasMockData
                  ? 'Clear demo data'
                  : 'Load demo data',
              subtitle: snapshot.hasMockData
                  ? 'Remove only documents tagged isMock'
                  : 'Explore with sample accounts and transactions',
              danger: snapshot.hasMockData,
              onTap: () => snapshot.hasMockData
                  ? _clearMockData(context)
                  : _loadDemoData(context),
            ),
            SettingsRow(
              icon: 'trash',
              title: 'Erase all data',
              subtitle: 'Remove everything from your account',
              danger: true,
              onTap: () => _erase(context),
              last: true,
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'accounts',
          title: 'Account',
          subtitle: 'Your Spendwiser identity',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'arrowRight',
              title: 'Sign out',
              subtitle: 'Clear local SMS queue and sign out',
              onTap: () => _showSignOut(context),
            ),
            SettingsRow(
              icon: 'trash',
              title: 'Delete account',
              subtitle: 'Remove your account and cloud data',
              danger: true,
              onTap: () => showDeleteAccountSheet(context),
              last: true,
            ),
          ],
        ),
        SettingsSectionHeader(
          icon: 'settings',
          title: 'About',
          subtitle: 'App information',
        ),
        SettingsCard(
          children: [
            SettingsRow(
              icon: 'sparkle',
              title: 'Spendwiser',
              subtitle: 'Version 1.0.0',
            ),
            SettingsRow(
              icon: 'refresh',
              title: 'Replay welcome',
              subtitle: 'See the intro again',
              onTap: widget.onReplayWelcome,
              last: true,
            ),
          ],
        ),
        const SizedBox(height: 28),
        Center(
          child: Column(
            children: [
              Text(
                'CRAFTED WITH CARE BY',
                style: AppTypography.sans(
                  size: 10,
                  color: c.mu,
                  weight: FontWeight.w600,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Hariharen',
                style: AppTypography.display(size: 24, color: c.tx),
              ),
              const SizedBox(height: 10),
              Pressable(
                onTap: () async {
                  final ok = await launchUrl(
                    Uri.parse('https://hariharen.space'),
                    mode: LaunchMode.externalApplication,
                  );
                  if (!ok && context.mounted) {
                    ref
                        .read(toastProvider.notifier)
                        .show('Could not open hariharen.space');
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: c.c1,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: c.ln),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: c.ac,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'hariharen.space',
                        style: AppTypography.sans(
                          size: 12,
                          color: c.tx,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _export(String label, {String? range}) async {
    final selectedRange = range ?? _range;
    _range = selectedRange;
    ref.read(toastProvider.notifier).show('Preparing $label…');
    try {
      final snapshot = ref.read(financeSnapshotProvider);
      if (label.contains('CSV')) {
        await BackupService.exportLedgerCsv(snapshot, selectedRange);
      } else if (label.contains('PDF')) {
        await BackupService.exportAnnualSummaryPdf(snapshot);
      } else if (label.contains('XLSX')) {
        await BackupService.exportStatementsXlsx(snapshot, selectedRange);
      } else if (label.contains('backup')) {
        await BackupService.exportFullBackup();
      } else {
        await BackupService.exportLedgerCsv(snapshot, selectedRange);
      }
      _logHistory(label);
    } catch (e) {
      ref.read(toastProvider.notifier).show('Export failed: $e');
    }
  }

  Future<void> _importBackup() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (picked.isEmpty) return;
      final file = File(picked.first.path!);
      final contents = await file.readAsString();
      final payload = BackupService.parseBackup(contents);
      await importBackupPayload(payload);
      ref.invalidate(firestoreFinanceStoreProvider);
      ref.invalidate(userProfileRepositoryProvider);
      ref.invalidate(settingsProvider);
      _logHistory('Restored backup');
      ref.read(toastProvider.notifier).show('Backup restored');
    } on FormatException catch (e) {
      ref.read(toastProvider.notifier).show(e.message);
    } catch (e) {
      ref.read(toastProvider.notifier).show('Restore failed: $e');
    }
  }

  Future<void> _editProfile(BuildContext context, AppSettings settings) async {
    final controller = TextEditingController(text: settings.userName);
    await showAppSheet<void>(
      context,
      (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle('Profile'),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Your name',
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: context.spend.c2,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: controller,
                textAlignVertical: TextAlignVertical.center,
                style: AppTypography.sans(size: 14, color: context.spend.tx),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  hintText: 'Your name',
                  hintStyle: AppTypography.sans(
                    size: 13,
                    color: context.spend.mu,
                  ),
                ),
              ),
            ),
          ),
          PrimaryButton(
            label: 'Save',
            onTap: () {
              final name = controller.text.trim();
              ref
                  .read(settingsProvider.notifier)
                  .patch(userName: name.isEmpty ? settings.userName : name);
              Navigator.of(sheetContext).pop();
            },
          ),
        ],
      ),
    );
    controller.dispose();
  }

  void _showDefaultAccount(BuildContext context) {
    final profile = ref.read(userProfileRepositoryProvider);
    final snapshot = ref.read(financeSnapshotProvider);
    final selected = profile?.defaultAccountId;
    showAppSheet<void>(
      context,
      (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(
            'Default account',
            subtitle: 'Used for quick capture, voice and scanned receipts.',
          ),
          const SizedBox(height: 12),
          if (snapshot.accounts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Add a bank account or cash balance first.',
                style: AppTypography.sans(
                  size: 13,
                  color: sheetContext.spend.mu,
                ),
              ),
            )
          else
            SettingsCard(
              children: [
                SettingsRow(
                  icon: 'settings',
                  title: 'Automatic',
                  subtitle: 'Use the merchant’s last account, or the first one',
                  trailing: selected == null
                      ? const AppPill(label: 'Active', active: true)
                      : null,
                  onTap: () async {
                    await profile?.setDefaultAccountId(null);
                    if (!sheetContext.mounted) return;
                    Navigator.of(sheetContext).pop();
                    if (mounted) setState(() {});
                    ref
                        .read(toastProvider.notifier)
                        .show('Default account set to automatic');
                  },
                ),
                for (var i = 0; i < snapshot.accounts.length; i++)
                  SettingsRow(
                    icon: 'accounts',
                    title: snapshot.accounts[i].name,
                    subtitle:
                        '${snapshot.accounts[i].type.label} · ${rupee(snapshot.accounts[i].balance)}',
                    trailing: selected == snapshot.accounts[i].id
                        ? const AppPill(label: 'Active', active: true)
                        : null,
                    onTap: () async {
                      await profile?.setDefaultAccountId(
                        snapshot.accounts[i].id,
                      );
                      if (!sheetContext.mounted) return;
                      Navigator.of(sheetContext).pop();
                      if (mounted) setState(() {});
                      ref
                          .read(toastProvider.notifier)
                          .show(
                            'Default account set to ${snapshot.accounts[i].name}',
                          );
                    },
                    last: i == snapshot.accounts.length - 1,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  void _showCategories(BuildContext context) {
    showAppSheet<void>(context, (sheetContext) => const CategoriesSheet());
  }

  void _showTags(BuildContext context) {
    showAppSheet<void>(context, (sheetContext) => const TagsSheet());
  }

  void _showNotifications(BuildContext context) {
    var bill = ref.read(settingsProvider).billReminders;
    var alerts = ref.read(settingsProvider).budgetAlerts;
    var daily = ref.read(settingsProvider).dailyReminder;
    var digest = ref.read(settingsProvider).weeklyDigest;
    var hour = ref.read(settingsProvider).reminderHour;
    var minute = ref.read(settingsProvider).reminderMinute;
    showAppSheet<void>(
      context,
      (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final c = context.spend;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle('Notifications'),
              const SizedBox(height: 8),
              AppCard(
                child: Column(
                  children: [
                    ToggleRow(
                      label: 'Bill reminders',
                      detail: '2 days before anything is due',
                      value: bill,
                      onChanged: (value) => setSheetState(() => bill = value),
                    ),
                    ToggleRow(
                      label: 'Budget alerts',
                      detail: 'When an envelope crosses its alert level',
                      value: alerts,
                      onChanged: (value) => setSheetState(() => alerts = value),
                    ),
                    ToggleRow(
                      label: 'Daily check-in',
                      detail: 'A nudge to log today\'s spends',
                      value: daily,
                      onChanged: (value) => setSheetState(() => daily = value),
                    ),
                    ToggleRow(
                      label: 'Weekly digest',
                      detail: 'Sunday summary of your week',
                      value: digest,
                      onChanged: (value) => setSheetState(() => digest = value),
                      last: true,
                    ),
                  ],
                ),
              ),
              Text(
                'Reminder time',
                style: AppTypography.sans(size: 12, color: c.mu),
              ),
              const SizedBox(height: 8),
              Pressable(
                onTap: () async {
                  final picked = await showTimePicker(
                    context: sheetContext,
                    initialTime: TimeOfDay(hour: hour, minute: minute),
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(alwaysUse24HourFormat: true),
                      child: child ?? const SizedBox.shrink(),
                    ),
                  );
                  if (picked == null) return;
                  setSheetState(() {
                    hour = picked.hour;
                    minute = picked.minute;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: c.c2,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
                        style: AppTypography.sans(size: 14, color: c.tx),
                      ),
                      const Spacer(),
                      SpendIcon('chevronDown', size: 16, color: c.mu),
                    ],
                  ),
                ),
              ),
              Text(
                'Used for daily check-ins, bill reminders and the weekly digest.',
                style: AppTypography.sans(size: 11, color: c.mu),
              ),
              AppButton(
                label: 'Send test notification',
                onTap: () async {
                  await NotificationsService.requestPermissions();
                  await NotificationsService.showNow(
                    'Spendwiser test',
                    'Notifications and deep linking are working on this device.',
                    id: 42,
                    payload: 'module:insights',
                  );
                },
              ),
              PrimaryButton(
                label: 'Save',
                onTap: () async {
                  await NotificationsService.requestPermissions();
                  ref
                      .read(settingsProvider.notifier)
                      .patch(
                        billReminders: bill,
                        budgetAlerts: alerts,
                        dailyReminder: daily,
                        weeklyDigest: digest,
                        reminderHour: hour,
                        reminderMinute: minute,
                      );
                  final snapshot = ref.read(financeSnapshotProvider);
                  final updated = ref.read(settingsProvider);
                  await NotificationsService.reschedule(snapshot, updated);
                  if (!sheetContext.mounted) return;
                  Navigator.of(sheetContext).pop();
                  ref
                      .read(toastProvider.notifier)
                      .show('Notification preferences saved');
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _setSmsEnabled(bool enabled) async {
    if (!enabled) {
      await SmsInbox.setEnabled(false);
      ref.read(settingsProvider.notifier).patch(smsCaptureEnabled: false);
      if (!mounted) return;
      ref.read(toastProvider.notifier).show('Bank SMS capture off');
      return;
    }
    final granted = await SmsInbox.requestPermission();
    if (!granted) {
      if (!mounted) return;
      ref.read(toastProvider.notifier).show('SMS permission was not granted');
      return;
    }
    await SmsInbox.setEnabled(true);
    ref.read(settingsProvider.notifier).patch(smsCaptureEnabled: true);
    await ref.read(smsReviewProvider.notifier).refresh();
    if (!mounted) return;
    ref.read(toastProvider.notifier).show('Bank SMS capture on');
  }

  void _showSms(BuildContext context) {
    showSmsSettingsSheet(context);
  }

  Future<void> _showAiSettings(
    BuildContext context,
    AppSettings settings,
  ) async {
    var provider = settings.aiProvider == AiProvider.none
        ? AiProvider.gemini
        : settings.aiProvider;
    final keyCtrl = TextEditingController(text: settings.aiApiKey);
    final modelCtrl = TextEditingController(text: settings.aiModel);
    var obscure = true;
    var testing = false;
    String? statusMsg;
    var statusOk = false;

    await showAppSheet<void>(
      context,
      (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final c = sheetContext.spend;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle('Ask Spendwiser AI (BYOK)'),
              const SizedBox(height: 6),
              Text(
                'Stored locally on your device. Gemini & OpenRouter offer free tiers — Spendwiser never sends your key anywhere else.',
                style: AppTypography.sans(size: 12, color: c.mu),
              ),
              const SizedBox(height: 16),
              Text(
                'Provider',
                style: AppTypography.sans(
                  size: 12,
                  color: c.mu,
                  weight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in AiProvider.values)
                    AppPill(
                      label: p == AiProvider.none ? 'Off (Local)' : p.label,
                      active: provider == p,
                      onTap: () => setSheetState(() {
                        provider = p;
                        statusMsg = null;
                      }),
                    ),
                ],
              ),
              if (provider != AiProvider.none) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'API Key',
                        style: AppTypography.sans(
                          size: 12,
                          color: c.mu,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setSheetState(() => obscure = !obscure),
                      child: Text(
                        obscure ? 'Show' : 'Hide',
                        style: AppTypography.sans(
                          size: 12,
                          color: c.ac,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: keyCtrl,
                  obscureText: obscure,
                  style: AppTypography.sans(size: 14, color: c.tx),
                  decoration: InputDecoration(
                    hintText: provider == AiProvider.gemini
                        ? 'AIza...'
                        : provider == AiProvider.openrouter
                        ? 'sk-or-v1-...'
                        : 'sk-ant-...',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Model (optional)',
                  style: AppTypography.sans(
                    size: 12,
                    color: c.mu,
                    weight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: modelCtrl,
                  style: AppTypography.sans(size: 14, color: c.tx),
                  decoration: InputDecoration(
                    hintText: 'Default: ${provider.defaultModel}',
                  ),
                ),
                if (statusMsg != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    statusMsg!,
                    style: AppTypography.sans(
                      size: 12,
                      color: statusOk ? c.ac : c.co,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                AppButton(
                  label: testing ? 'Testing connection…' : 'Test connection',
                  centered: true,
                  onTap: testing
                      ? null
                      : () async {
                          setSheetState(() {
                            testing = true;
                            statusMsg = null;
                          });
                          try {
                            await AskAiClient.testConnection(
                              provider: provider,
                              apiKey: keyCtrl.text,
                              model: modelCtrl.text,
                            );
                            if (!sheetContext.mounted) return;
                            setSheetState(() {
                              testing = false;
                              statusOk = true;
                              statusMsg = 'Connected to ${provider.label}!';
                            });
                          } on AskAiException catch (e) {
                            if (!sheetContext.mounted) return;
                            setSheetState(() {
                              testing = false;
                              statusOk = false;
                              statusMsg = e.message;
                            });
                          }
                        },
                ),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Save',
                onTap: () {
                  ref.read(settingsProvider.notifier).patch(
                    aiProvider: provider,
                    aiApiKey: provider == AiProvider.none
                        ? ''
                        : keyCtrl.text.trim(),
                    aiModel: provider == AiProvider.none
                        ? ''
                        : modelCtrl.text.trim(),
                  );
                  Navigator.of(sheetContext).pop();
                  ref.read(toastProvider.notifier).show(
                    provider == AiProvider.none || keyCtrl.text.trim().isEmpty
                        ? 'Ask Spendwiser set to local mode'
                        : '${provider.label} saved',
                  );
                },
              ),
              if (settings.hasAiKey) ...[
                const SizedBox(height: 8),
                AppButton(
                  label: 'Clear API key',
                  color: c.co,
                  centered: true,
                  onTap: () {
                    ref.read(settingsProvider.notifier).patch(
                      aiProvider: AiProvider.none,
                      aiApiKey: '',
                      aiModel: '',
                    );
                    Navigator.of(sheetContext).pop();
                    ref.read(toastProvider.notifier).show('API key cleared');
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  String _autoLockLabel(int minutes) {
    if (minutes <= 0) return 'Immediate';
    if (minutes == 60) return '1 hr';
    return '$minutes min';
  }

  void _showPinVault(BuildContext context) {
    showAppSheet<void>(
      context,
      (sheetContext) => Consumer(
        builder: (builderContext, sheetRef, _) {
          final c = builderContext.spend;
          final security = sheetRef.watch(securityProvider);
          final hasPin = security.hasPin;
          final biometrics = security.biometricsEnabled;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(
                'PIN & biometrics',
                subtitle: 'Protect your financial data with device security.',
              ),
              const SizedBox(height: 12),
              AppCard(
                child: Column(
                  children: [
                    ToggleRow(
                      label: 'App PIN',
                      detail: hasPin ? '4-digit PIN configured' : 'Not set',
                      value: hasPin,
                      onChanged: (v) {
                        Navigator.of(sheetContext).pop();
                        if (!v) {
                          _showPinVerification(
                            context,
                            title: 'Remove PIN',
                            subtitle:
                                'Enter your current PIN to turn off app lock.',
                            onVerified: () async {
                              await ref
                                  .read(securityProvider.notifier)
                                  .removePin();
                              if (!mounted) return;
                              ref
                                  .read(toastProvider.notifier)
                                  .show('App PIN removed');
                            },
                          );
                        } else {
                          _showPinSetup(context, mode: PinSheetMode.setup);
                        }
                      },
                    ),
                    ToggleRow(
                      label: 'Face ID / Fingerprint',
                      detail: !security.biometricsSupported
                          ? 'Not available on device'
                          : !hasPin
                          ? 'Set a PIN first'
                          : 'Fast biometric unlock',
                      value: biometrics,
                      onChanged: (v) async {
                        if (!hasPin) {
                          ref
                              .read(toastProvider.notifier)
                              .show('Set a PIN first');
                          return;
                        }
                        if (v) {
                          final verified = await ref
                              .read(securityProvider.notifier)
                              .authenticateBiometrics(
                                reason: 'Verify fingerprint or face to enable biometric unlock',
                                isSetup: true,
                              );
                          if (!mounted) return;
                          if (verified) {
                            await ref
                                .read(securityProvider.notifier)
                                .setBiometricsEnabled(true);
                            if (!mounted) return;
                            ref
                                .read(toastProvider.notifier)
                                .show('Biometrics enabled');
                          } else {
                            ref
                                .read(toastProvider.notifier)
                                .show('Biometric setup canceled or failed');
                          }
                        } else {
                          await ref
                              .read(securityProvider.notifier)
                              .setBiometricsEnabled(false);
                          if (!mounted) return;
                          ref
                              .read(toastProvider.notifier)
                              .show('Biometrics disabled');
                        }
                      },
                      last: !hasPin,
                    ),
                    if (hasPin)
                      AppButton(
                        label: 'Change PIN',
                        centered: true,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _showPinSetup(context, mode: PinSheetMode.change);
                        },
                      ),
                  ],
                ),
              ),
              if (hasPin) ...[
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Auto-lock after unlock',
                        style: AppTypography.sans(
                          size: 13,
                          color: c.tx,
                          weight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Stay unlocked while switching apps during this window.',
                        style: AppTypography.sans(size: 11, color: c.mu),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final mins in const [0, 1, 5, 15, 30, 60])
                            AppPill(
                              label: _autoLockLabel(mins),
                              active: security.autoLockMinutes == mins,
                              onTap: () => sheetRef
                                  .read(securityProvider.notifier)
                                  .setAutoLockMinutes(mins),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (!hasPin)
                PrimaryButton(
                  label: 'Set 4-digit PIN',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _showPinSetup(context, mode: PinSheetMode.setup);
                  },
                )
              else
                PrimaryButton(
                  label: 'Lock app now',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref.read(securityProvider.notifier).lock();
                    widget.onLock();
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  void _showPinSetup(
    BuildContext context, {
    PinSheetMode mode = PinSheetMode.setup,
  }) {
    showAppSheet<void>(context, (sheetContext) => PinSetupSheet(mode: mode));
  }

  void _showPinVerification(
    BuildContext context, {
    required String title,
    required String subtitle,
    required VoidCallback onVerified,
  }) {
    showAppSheet<void>(
      context,
      (sheetContext) => PinSetupSheet(
        mode: PinSheetMode.verify,
        titleOverride: title,
        subtitleOverride: subtitle,
        onVerified: () {
          Navigator.of(sheetContext).pop();
          onVerified();
        },
      ),
    );
  }

  void _showExport(BuildContext context) {
    var range = _range;
    showAppSheet<void>(
      context,
      (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(
                'Export data',
                subtitle: 'Choose a range, then a format.',
              ),
              const SizedBox(height: 12),
              SegmentedControl<String>(
                options: const [
                  SegmentedOption('m', 'This month'),
                  SegmentedOption('f', 'FY 26–27'),
                  SegmentedOption('a', 'All time'),
                ],
                selected: range,
                onChanged: (value) => setSheetState(() => range = value),
              ),
              const SizedBox(height: 12),
              SettingsCard(
                children: [
                  SettingsRow(
                    icon: 'ledger',
                    title: 'Ledger · CSV',
                    subtitle: 'Transactions in the selected range',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _export('Ledger · CSV', range: range);
                    },
                  ),
                  SettingsRow(
                    icon: 'receipt',
                    title: 'Annual summary · PDF',
                    subtitle: 'Income, spend and category totals',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _export('Annual summary · PDF', range: range);
                    },
                  ),
                  SettingsRow(
                    icon: 'cards',
                    title: 'Statements · XLSX',
                    subtitle: 'Card statements in the selected range',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _export('Statements · XLSX', range: range);
                    },
                  ),
                  SettingsRow(
                    icon: 'vault',
                    title: 'Full backup · JSON',
                    subtitle: 'Everything, compatible with the web app',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _export('Full backup · JSON', range: range);
                    },
                    last: true,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Exports open your device share sheet. Backup files can be restored below.',
                style: AppTypography.sans(
                  size: 12,
                  color: sheetContext.spend.mu,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showBackup(BuildContext context) {
    showAppSheet<void>(
      context,
      (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(
            'Backup & restore',
            subtitle: 'Full JSON backups, compatible with the web app.',
          ),
          const SizedBox(height: 12),
          SettingsCard(
            children: [
              SettingsRow(
                icon: 'upload',
                title: 'Create full backup',
                subtitle: 'Export accounts, transactions, budgets and more',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _export('Full backup · JSON');
                },
              ),
              SettingsRow(
                icon: 'download',
                title: 'Restore from backup',
                subtitle: 'Pick a JSON backup file',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _importBackup();
                },
                last: true,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'The backup file is plain JSON. Keep it somewhere safe.',
            style: AppTypography.sans(size: 12, color: sheetContext.spend.mu),
          ),
        ],
      ),
    );
  }

  void _showHistory(BuildContext context) {
    final entries = _history
        .where((entry) => entry[0] != 'No backups yet')
        .toList();
    showAppSheet<void>(
      context,
      (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(
            'Backup history',
            subtitle: 'Recent exports and restores on this device.',
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'No backups yet. Create one from Backup & restore.',
                style: AppTypography.sans(
                  size: 13,
                  color: sheetContext.spend.mu,
                ),
              ),
            )
          else
            SettingsCard(
              children: [
                for (var i = 0; i < entries.length; i++)
                  SettingsRow(
                    icon: 'check',
                    title: entries[i][0],
                    subtitle: entries[i][1],
                    last: i == entries.length - 1,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  void _showSignOut(BuildContext context) {
    showAppSheet<void>(
      context,
      (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(
            'Sign out?',
            subtitle:
                'Your cloud data stays safe. The local SMS queue is cleared.',
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            label: 'Sign out',
            onTap: () async {
              Navigator.of(sheetContext).pop();
              await SmsInbox.clear();
              await ref.read(authServiceProvider).signOut();
            },
          ),
        ],
      ),
    );
  }

  void _loadDemoData(BuildContext context) {
    showAppSheet<void>(
      context,
      (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(
            'Load demo data?',
            subtitle: 'Adds sample data tagged as demo.',
          ),
          Text(
            'Accounts, cards, transactions, budgets, goals and loans are added '
            'alongside anything you already have. Clear demo data at any time.',
            style: AppTypography.sans(size: 14, color: sheetContext.spend.mu),
          ),
          PrimaryButton(
            label: 'Load demo data',
            onTap: () async {
              await ref.read(financeRepositoryProvider).loadDemoData();
              if (!sheetContext.mounted) return;
              Navigator.of(sheetContext).pop();
              ref.read(toastProvider.notifier).show('Demo data loaded');
            },
          ),
        ],
      ),
    );
  }

  void _clearMockData(BuildContext context) {
    showAppSheet<void>(
      context,
      (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(
            'Clear mock data?',
            subtitle: 'Only documents tagged isMock are removed.',
          ),
          Text(
            'Your real transactions, accounts, budgets, goals and loans stay untouched.',
            style: AppTypography.sans(size: 14, color: sheetContext.spend.mu),
          ),
          PrimaryButton(
            label: 'Clear mock data',
            onTap: () async {
              await ref.read(financeRepositoryProvider).clearMockData();
              if (!sheetContext.mounted) return;
              Navigator.of(sheetContext).pop();
              ref.read(toastProvider.notifier).show('Mock data cleared');
            },
          ),
        ],
      ),
    );
  }

  void _erase(BuildContext context) {
    showAppSheet<void>(
      context,
      (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle('Erase everything?'),
          Text(
            'This removes every transaction, account, card, budget, goal, loan and recurring rule from your Spendwiser account. Export a backup first.',
            style: AppTypography.sans(size: 14, color: sheetContext.spend.mu),
          ),
          PrimaryButton(
            label: 'Back up first',
            onTap: () => _export('Full backup · JSON'),
          ),
          AppButton(
            label: 'Erase',
            color: sheetContext.spend.co,
            centered: true,
            onTap: () async {
              await ref.read(financeRepositoryProvider).startFresh();
              if (!sheetContext.mounted) return;
              Navigator.of(sheetContext).pop();
              widget.onReset();
              ref.read(toastProvider.notifier).show('All data erased');
            },
          ),
        ],
      ),
    );
  }
}

class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final String icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: s.isNeobrutalism ? c.ac : c.ac.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: s.isNeobrutalism
                  ? Border.all(color: s.border, width: s.thinBorderWidth)
                  : null,
            ),
            alignment: Alignment.center,
            child: SpendIcon(
              icon,
              size: 16,
              color: s.isNeobrutalism ? c.aci : c.ac,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.sans(
                    size: 13,
                    color: c.tx,
                    weight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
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

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      margin: EdgeInsets.zero,
      clip: true,
      child: Column(children: children),
    );
  }
}

class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.last = false,
    this.danger = false,
  });

  final String icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool last;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    final color = danger ? c.co : c.ac;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(
                  color: c.ln,
                  width: s.isNeobrutalism ? 2 : 1,
                ),
              ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  IconTile(icon: icon, color: color, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.sans(
                            size: 14,
                            color: danger ? c.co : c.tx,
                            weight: FontWeight.w500,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.sans(size: 12, color: c.mu),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ] else if (onTap != null) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: SpendIcon('chevronRight', size: 16, color: c.mu),
            ),
          ],
        ],
      ),
    );
  }
}

class SettingBlock extends StatelessWidget {
  const SettingBlock({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: AppTypography.sans(size: 12, color: context.spend.mu),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.skin;
    return Container(
      height: s.isNeobrutalism ? 2 : 1,
      color: context.spend.ln,
    );
  }
}

class _SkinOptionTile extends StatelessWidget {
  const _SkinOptionTile({
    required this.skin,
    required this.selected,
    required this.onTap,
  });

  final AppSkinId skin;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    final bg = selected
        ? (s.isNeobrutalism ? s.primary : c.ac.withValues(alpha: 0.14))
        : c.c2;
    final titleColor = selected && s.isNeobrutalism ? s.bentoInk : c.tx;
    final subColor = selected && s.isNeobrutalism
        ? s.bentoInk.withValues(alpha: 0.78)
        : c.mu;

    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(s.tileRadius),
          border: Border.all(
            color: s.isNeobrutalism
                ? s.border
                : (selected ? c.ac : c.ln),
            width: s.isNeobrutalism ? s.thinBorderWidth : (selected ? 1.5 : 1),
          ),
          boxShadow: s.isNeobrutalism && selected
              ? s.hardShadow(offset: const Offset(3, 3))
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var i = 0; i < skin.previewColors.length; i++)
                  Container(
                    width: 12,
                    height: 12,
                    margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
                    decoration: BoxDecoration(
                      color: skin.previewColors[i],
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: s.isNeobrutalism ? s.border : c.ln,
                        width: s.isNeobrutalism ? 1.5 : 0.75,
                      ),
                    ),
                  ),
                const Spacer(),
                if (selected)
                  SpendIcon(
                    'check',
                    size: 14,
                    color: s.isNeobrutalism ? s.bentoInk : c.ac,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              skin.label,
              style: AppTypography.sans(
                size: 13,
                color: titleColor,
                weight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              skin.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.sans(
                size: 10,
                color: subColor,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AccentDot extends StatelessWidget {
  const AccentDot({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: s.useGradients ? null : color,
          gradient: s.useGradients
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [color, AppColors.accentSecondary(color)],
                )
              : null,
          shape: BoxShape.circle,
          border: Border.all(
            color: s.isNeobrutalism ? s.border : (selected ? c.tx : c.ln),
            width: s.isNeobrutalism
                ? (selected ? 3 : 2)
                : (selected ? 2 : 1),
          ),
          boxShadow: s.isNeobrutalism
              ? (selected ? s.hardShadow(offset: const Offset(2, 2)) : null)
              : (selected
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.45),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : null),
        ),
      ),
    );
  }
}

class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.label,
    required this.detail,
    required this.value,
    required this.onChanged,
    this.last = false,
  });

  final String label;
  final String detail;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: c.ln)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTypography.sans(size: 14, color: c.tx)),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    style: AppTypography.sans(size: 12, color: c.mu),
                  ),
              ],
            ),
          ),
          AppToggle(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
