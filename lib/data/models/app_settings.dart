import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/skin/app_skin.dart';
import '../../features/shell/app_module.dart';

enum AppThemeMode { dark, light }

enum AppFontMode { dmSans, serif, mono }

enum AppNavigationMode { orb, navbar }

enum AiProvider {
  none('Off (Local only)', ''),
  gemini('Google Gemini', 'gemini-2.5-flash'),
  openrouter('OpenRouter', 'openrouter/free'),
  claude('Anthropic Claude', 'claude-3-5-haiku-latest');

  const AiProvider(this.label, this.defaultModel);
  final String label;
  final String defaultModel;
}

/// Reorderable / hideable Home widgets, mirroring the prototype's Customize
/// Home sheet.
enum HomeWidget {
  netWorth('Balance'),
  quickAdd('Quick add'),
  safeRing('Cash runway'),
  comingUp('Coming up'),
  debt('Debt'),
  emis('Next EMIs'),
  streak('Streak & buffer'),
  forecast('Cash-flow forecast'),
  goals('Goals'),
  recent('Recent');

  const HomeWidget(this.label);
  final String label;
}

/// Default Home layout. The old standalone forecast card is folded into the
/// cash-runway hero, so it is intentionally excluded.
const defaultHomeWidgets = <HomeWidget>[
  HomeWidget.netWorth,
  HomeWidget.quickAdd,
  HomeWidget.safeRing,
  HomeWidget.comingUp,
  HomeWidget.emis,
  HomeWidget.streak,
  HomeWidget.goals,
  HomeWidget.recent,
];

const defaultNavbarLeft = <AppModule>[
  AppModule.home,
  AppModule.ledger,
];

const defaultNavbarRight = <AppModule>[
  AppModule.cards,
  AppModule.debt,
];

const expandedNavbarLeft = <AppModule>[
  AppModule.home,
  AppModule.ledger,
  AppModule.accounts,
];

const expandedNavbarRight = <AppModule>[
  AppModule.cards,
  AppModule.debt,
  AppModule.settings,
];

@immutable
class AppSettings {
  const AppSettings({
    this.skin = AppSkinId.classic,
    this.mixAndMatchSkins = false,
    this.lightSkin = AppSkinId.neobrutalism,
    this.darkSkin = AppSkinId.classic,
    this.theme = AppThemeMode.dark,
    this.accent = AppColors.ac,
    this.font = AppFontMode.dmSans,
    this.navigation = AppNavigationMode.orb,
    this.navbarLeft = defaultNavbarLeft,
    this.navbarRight = defaultNavbarRight,
    this.userName = 'Arjun',
    this.hideBalances = false,
    this.haptics = true,
    this.budgetAlerts = true,
    this.onboardingSeen = false,
    this.roundUps = false,
    this.monthStart = 1,
    this.homeWidgets = defaultHomeWidgets,
    this.hiddenWidgets = const <HomeWidget>{},
    this.billReminders = true,
    this.dailyReminder = true,
    this.weeklyDigest = false,
    this.smsCaptureEnabled = true,
    this.reminderHour = 20,
    this.reminderMinute = 0,
    this.categories = AppColors.categories,
    this.aiProvider = AiProvider.none,
    this.aiApiKey = '',
    this.aiModel = '',
    this.excludedBalanceAccountIds = const <String>[],
    this.cardOrder = const <String>[],
  });

  final AppSkinId skin;
  final bool mixAndMatchSkins;
  final AppSkinId lightSkin;
  final AppSkinId darkSkin;
  final AppThemeMode theme;
  final Color accent;
  final AppFontMode font;
  final AppNavigationMode navigation;
  final List<AppModule> navbarLeft;
  final List<AppModule> navbarRight;
  final String userName;
  final bool hideBalances;
  final bool haptics;
  final bool budgetAlerts;
  final bool onboardingSeen;
  final bool roundUps;
  final int monthStart;
  final List<HomeWidget> homeWidgets;
  final Set<HomeWidget> hiddenWidgets;
  final bool billReminders;
  final bool dailyReminder;
  final bool weeklyDigest;
  final bool smsCaptureEnabled;
  final int reminderHour;
  final int reminderMinute;
  final Map<String, Color> categories;
  final AiProvider aiProvider;
  final String aiApiKey;
  final String aiModel;

  /// Account IDs excluded from the Home "Current Balance" hero (e.g. a
  /// savings account that is not used for day-to-day spending). IDs that no
  /// longer exist are ignored wherever this list is applied.
  final List<String> excludedBalanceAccountIds;

  /// Credit-card ids in the order the user chose on the Cards screen. Cards
  /// not listed (new ones) go after those listed, in their natural order.
  final List<String> cardOrder;

  bool get hasAiKey =>
      aiProvider != AiProvider.none && aiApiKey.trim().isNotEmpty;

  String get effectiveAiModel => aiModel.trim().isNotEmpty
      ? aiModel.trim()
      : aiProvider.defaultModel;

  bool get isDark => theme == AppThemeMode.dark;

  AppSkinId get effectiveSkin =>
      mixAndMatchSkins ? (isDark ? darkSkin : lightSkin) : skin;

  String get reminderLabel =>
      '${reminderHour.toString().padLeft(2, '0')}:${reminderMinute.toString().padLeft(2, '0')}';

  String get initials {
    final parts = userName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'AR';
    if (parts.length == 1) {
      final name = parts.first;
      return name.substring(0, name.length < 2 ? name.length : 2).toUpperCase();
    }
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  String get themeLabel => isDark ? 'Dark' : 'Light';

  AppSettings copyWith({
    AppSkinId? skin,
    bool? mixAndMatchSkins,
    AppSkinId? lightSkin,
    AppSkinId? darkSkin,
    AppThemeMode? theme,
    Color? accent,
    AppFontMode? font,
    AppNavigationMode? navigation,
    List<AppModule>? navbarLeft,
    List<AppModule>? navbarRight,
    String? userName,
    bool? hideBalances,
    bool? haptics,
    bool? budgetAlerts,
    bool? onboardingSeen,
    bool? roundUps,
    int? monthStart,
    List<HomeWidget>? homeWidgets,
    Set<HomeWidget>? hiddenWidgets,
    bool? billReminders,
    bool? dailyReminder,
    bool? weeklyDigest,
    bool? smsCaptureEnabled,
    int? reminderHour,
    int? reminderMinute,
    Map<String, Color>? categories,
    AiProvider? aiProvider,
    String? aiApiKey,
    String? aiModel,
    List<String>? excludedBalanceAccountIds,
    List<String>? cardOrder,
  }) {
    return AppSettings(
      skin: skin ?? this.skin,
      mixAndMatchSkins: mixAndMatchSkins ?? this.mixAndMatchSkins,
      lightSkin: lightSkin ?? this.lightSkin,
      darkSkin: darkSkin ?? this.darkSkin,
      theme: theme ?? this.theme,
      accent: accent ?? this.accent,
      font: font ?? this.font,
      navigation: navigation ?? this.navigation,
      navbarLeft: navbarLeft ?? this.navbarLeft,
      navbarRight: navbarRight ?? this.navbarRight,
      userName: userName ?? this.userName,
      hideBalances: hideBalances ?? this.hideBalances,
      haptics: haptics ?? this.haptics,
      budgetAlerts: budgetAlerts ?? this.budgetAlerts,
      onboardingSeen: onboardingSeen ?? this.onboardingSeen,
      roundUps: roundUps ?? this.roundUps,
      monthStart: monthStart ?? this.monthStart,
      homeWidgets: homeWidgets ?? this.homeWidgets,
      hiddenWidgets: hiddenWidgets ?? this.hiddenWidgets,
      billReminders: billReminders ?? this.billReminders,
      dailyReminder: dailyReminder ?? this.dailyReminder,
      weeklyDigest: weeklyDigest ?? this.weeklyDigest,
      smsCaptureEnabled: smsCaptureEnabled ?? this.smsCaptureEnabled,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      categories: categories ?? this.categories,
      aiProvider: aiProvider ?? this.aiProvider,
      aiApiKey: aiApiKey ?? this.aiApiKey,
      aiModel: aiModel ?? this.aiModel,
      excludedBalanceAccountIds:
          excludedBalanceAccountIds ?? this.excludedBalanceAccountIds,
      cardOrder: cardOrder ?? this.cardOrder,
    );
  }

  Map<String, dynamic> toJson() => {
    'skin': skin.id,
    'mixAndMatchSkins': mixAndMatchSkins,
    'lightSkin': lightSkin.id,
    'darkSkin': darkSkin.id,
    'theme': theme.name,
    'accent': accent.toARGB32(),
    'font': font.name,
    'navigation': navigation.name,
    'navbarLeft': navbarLeft.map((m) => m.id).toList(),
    'navbarRight': navbarRight.map((m) => m.id).toList(),
    'userName': userName,
    'hideBalances': hideBalances,
    'haptics': haptics,
    'budgetAlerts': budgetAlerts,
    'onboardingSeen': onboardingSeen,
    'roundUps': roundUps,
    'monthStart': monthStart,
    'homeWidgets': homeWidgets.map((e) => e.name).toList(),
    'hiddenWidgets': hiddenWidgets.map((e) => e.name).toList(),
    'billReminders': billReminders,
    'dailyReminder': dailyReminder,
    'weeklyDigest': weeklyDigest,
    'smsCaptureEnabled': smsCaptureEnabled,
    'reminderHour': reminderHour,
    'reminderMinute': reminderMinute,
    'categories': categories.map((k, v) => MapEntry(k, v.toARGB32())),
    'aiProvider': aiProvider.name,
    'aiApiKey': aiApiKey,
    'aiModel': aiModel,
    'excludedBalanceAccountIds': excludedBalanceAccountIds,
    'cardOrder': cardOrder,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    skin: AppSkinId.fromId(j['skin'] as String?),
    mixAndMatchSkins: j['mixAndMatchSkins'] as bool? ?? false,
    lightSkin: j['lightSkin'] == null
        ? AppSkinId.neobrutalism
        : AppSkinId.fromId(j['lightSkin'] as String?),
    darkSkin: j['darkSkin'] == null
        ? AppSkinId.classic
        : AppSkinId.fromId(j['darkSkin'] as String?),
    theme: AppThemeMode.values.firstWhere(
      (e) => e.name == j['theme'],
      orElse: () => AppThemeMode.dark,
    ),
    accent: AppColors.normalizeAccent(
      Color(((j['accent'] as num?) ?? 0xFFD4FF3A).toInt()),
    ),
    font: AppFontMode.values.firstWhere(
      (e) => e.name == j['font'],
      orElse: () => AppFontMode.dmSans,
    ),
    navigation: AppNavigationMode.values.firstWhere(
      (e) => e.name == j['navigation'],
      orElse: () => AppNavigationMode.orb,
    ),
    navbarLeft: _parseNavbarModules(j['navbarLeft'], defaultNavbarLeft),
    navbarRight: _parseNavbarModules(j['navbarRight'], defaultNavbarRight),
    userName: j['userName'] as String? ?? 'Arjun',
    hideBalances: j['hideBalances'] as bool? ?? false,
    haptics: j['haptics'] as bool? ?? true,
    budgetAlerts: j['budgetAlerts'] as bool? ?? true,
    onboardingSeen: j['onboardingSeen'] as bool? ?? false,
    roundUps: j['roundUps'] as bool? ?? false,
    monthStart: (j['monthStart'] as num? ?? 1).toInt(),
    homeWidgets:
        ((j['homeWidgets'] as List?) ??
                defaultHomeWidgets.map((widget) => widget.name).toList())
            .map(
              (name) => HomeWidget.values.firstWhere(
                (widget) => widget.name == name,
                orElse: () => HomeWidget.netWorth,
              ),
            )
            .where((widget) => widget != HomeWidget.forecast)
            .toList(),
    hiddenWidgets: ((j['hiddenWidgets'] as List?) ?? [])
        .map(
          (e) => HomeWidget.values.firstWhere(
            (w) => w.name == e,
            orElse: () => HomeWidget.netWorth,
          ),
        )
        .toSet(),
    billReminders: j['billReminders'] as bool? ?? true,
    dailyReminder: j['dailyReminder'] as bool? ?? true,
    weeklyDigest: j['weeklyDigest'] as bool? ?? false,
    smsCaptureEnabled: j['smsCaptureEnabled'] as bool? ?? true,
    reminderHour: ((j['reminderHour'] as num?)?.toInt() ?? 20)
        .clamp(0, 23)
        .toInt(),
    reminderMinute: ((j['reminderMinute'] as num?)?.toInt() ?? 0)
        .clamp(0, 59)
        .toInt(),
    categories: ((j['categories'] as Map?) ?? {}).map(
      (k, v) => MapEntry(k as String, Color((v as num).toInt())),
    ),
    aiProvider: AiProvider.values.firstWhere(
      (e) => e.name == j['aiProvider'],
      orElse: () => AiProvider.none,
    ),
    aiApiKey: j['aiApiKey'] as String? ?? '',
    aiModel: j['aiModel'] as String? ?? '',
    excludedBalanceAccountIds: ((j['excludedBalanceAccountIds'] as List?) ?? [])
        .map((e) => '$e')
        .where((id) => id.isNotEmpty)
        .toList(),
    cardOrder: ((j['cardOrder'] as List?) ?? [])
        .map((e) => '$e')
        .where((id) => id.isNotEmpty)
        .toList(),
  );

  static List<AppModule> _parseNavbarModules(
    dynamic raw,
    List<AppModule> fallback,
  ) {
    if (raw is! List || raw.isEmpty) return fallback;
    final parsed = <AppModule>[];
    for (final item in raw) {
      final id = '$item';
      final match = AppModule.values.where((m) => m.id == id);
      if (match.isNotEmpty) parsed.add(match.first);
    }
    if (parsed.isEmpty) return fallback;
    return parsed.take(3).toList(growable: false);
  }
}
