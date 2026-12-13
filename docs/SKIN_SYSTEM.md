# Spendwiser Skin System — Architecture & Developer Guide

Spendwiser's visual layer is powered by a **token-driven, swappable skin system**. App logic, state management, persistence, and features remain 100% decoupled from visual presentation—switching skins transforms colors, typography, radii, borders, shadows, blur/gradients, press physics, charts, and navigation chrome globally.

---

## 1. Architecture Overview

```text
AppSettings (Hive 'settingsJson' + Firestore)
  └─ skin: AppSkinId (classic | neobrutalism)
  └─ theme: AppThemeMode (dark | light)
  └─ accent: Color
  └─ font: AppFontMode (dmSans | serif | mono)
        │
        ▼
SkinRegistry.resolve(...)
  └─ Produces immutable SpendSkin (ThemeExtension)
        │
        ▼
AppTheme.build(settings)
  ├─ Derives SpendColors.fromSkin(skin)
  ├─ Attaches [spend, skin] to ThemeData.extensions
  └─ Configures Material ThemeData (dialogs, sheets, dividers, sliders)
        │
        ▼
Widgets & CustomPainters
  ├─ context.skin  ──► Radii, borders, shadows, bentoPalette, flags
  ├─ context.spend ──► Semantic color aliases (bg, c1, c2, tx, mu, ln, ac...)
  └─ AppTypography ──► Active skin + fontMode typeface & weights
```

---

## 2. Core Files

| File | Responsibility |
| :--- | :--- |
| `lib/core/theme/skin/app_skin.dart` | `AppSkinId` enum (`classic`, `neobrutalism`), labels, subtitles, and 4-color preview swatches. |
| `lib/core/theme/skin/spend_skin.dart` | `SpendSkin` `ThemeExtension` (all visual tokens + helper methods) and `context.skin` extension. |
| `lib/core/theme/skin/skin_registry.dart` | `SkinRegistry.resolve(...)` factory building each skin for both Light and Dark modes. |
| `lib/core/theme/app_colors.dart` | `AppColors` constants + `SpendColors.fromSkin(SpendSkin)` bridge (`context.spend`). |
| `lib/core/theme/app_typography.dart` | `AppTypography` with `skinId` + `fontMode` resolution (`InstrumentSerif`, `DMSans`, `BricolageGrotesque`, `monospace`). |
| `lib/core/theme/app_theme.dart` | `AppTheme.build(AppSettings)` wiring `SpendSkin` and `SpendColors` into `ThemeData`. |
| `lib/data/models/app_settings.dart` | Persists `skin` in `AppSettings` (`toJson` / `fromJson` / `copyWith`). |
| `lib/data/firebase/user_profile_repository.dart` | Syncs `skin` in Firestore `mobilePrefs` (`encode` / `decode`). |
| `lib/core/state/providers.dart` | `SettingsNotifier.patch(skin: ...)` updates and persists the active skin. |
| `lib/app.dart` | Syncs `AppTypography.skinId = settings.skin` on startup and settings changes. |
| `lib/features/settings/settings_screen.dart` | **Appearance → Skin** picker (`_SkinOptionTile`). |

---

## 3. `SpendSkin` Token Reference

Every widget and custom painter reads from `final s = context.skin;` (and `final c = context.spend;` for color shorthand).

### Color Roles
* `canvas` (`c.bg`): Root screen background.
* `surface` (`c.c1`): Primary card, sheet, and dialog background.
* `surfaceAlt` (`c.c2`): Recessed input, pill, and secondary surface background.
* `ink` (`c.tx`): Primary text and icon color.
* `muted` (`c.mu`): Secondary labels, captions, and hints.
* `border` (`c.ln`): Hairline divider or structural outline color.
* `primary` (`c.ac`) / `primarySecondary` (`c.ac2`) / `onPrimary` (`c.aci`): Primary CTA and active highlight colors.
* `danger` (`c.co`), `positive`, `warning`, `info`: Semantic status colors.
* `shadowColor`: Shadow color (soft alpha in Classic, solid ink/black in Neobrutalism).
* `bentoPalette`: List of saturated fills for multi-color bento tiles.
* `bentoInk`: Guaranteed high-contrast ink (`#14110F`) used on top of saturated `bentoPalette` fills regardless of dark/light mode.

### Typography Roles
* `displayFont` / `bodyFont`: Active font families.
* `displayWeight`, `headingWeight`, `bodyWeight`, `labelWeight`: Skin-appropriate font weights (e.g. `w400` serif in Classic vs. `w800` heavy in Neobrutalism).

### Radii, Borders & Shadows
* **Radii**: `cardRadius`, `heroRadius`, `tileRadius`, `buttonRadius`, `inputRadius`, `pillRadius`, `sheetRadius`, `dialogRadius`.
* **Borders**: `borderWidth` (cards, buttons, sheets, nav), `thinBorderWidth` (pills, toggles, inputs, chips).
* **Shadows**: `shadowOffset`, `smallShadowOffset`, `cardShadow`, `buttonShadow`, `navShadow`, plus `s.hardShadow(offset: ...)` helper.

### Behavior & Rendering Flags
* `useBlur`: Enables `BackdropFilter` glass blur (`true` in Classic, `false` in Neobrutalism). *Note: Privacy balance blur (`HideableMoney`) remains functional in all skins.*
* `useGradients`: Enables `LinearGradient` / `RadialGradient` fills (`true` in Classic, `false` in Neobrutalism).
* `useAtmosphere`: Enables the drifting 4-gradient `AtmosphereBackground` (`true` in Classic, `false` in Neobrutalism).
* `bentoLayout`: Enables multi-color saturated bento tile styling (`s.bentoColor(index)`).
* `pressMovesIntoShadow`: Switches `Pressable` from scale-down (`0.97`) to translating `(+3, +3)` into the hard offset shadow.
* `chartBarOutlineWidth` & `chartBarRadius`: Controls chunky ink outlines and corner radii on `SimpleBarChart` and `GroupedBarChart`.

---

## 4. Built-in Skins Comparison

| Aspect | Classic (`AppSkinId.classic`) | Neobrutalism (`AppSkinId.neobrutalism`) |
| :--- | :--- | :--- |
| **Canvas (Light / Dark)** | `#F3F0E9` Paper / `#09090B` Obsidian | `#ECE8FF` Lilac Paper / `#14110F` Deep Ink |
| **Surfaces** | Glass gradients + hairline `1px` borders | Flat white / `#211C28` + `3px` solid borders |
| **Shadows** | Soft diffused `BoxShadow` (blur 26–36) | Hard `(4, 4)` offset shadow (`blurRadius: 0`) |
| **Bento Palette** | Neutral / subtle accent glow | Yellow `#FFE14D`, Pink `#FF8FB8`, Mint `#7BE0B0`, Blue `#7FB5FF`, Orange `#FF9A4A` |
| **Typography** | `InstrumentSerif` + `DMSans` | `BricolageGrotesque` (bold/extrabold numbers & headings) |
| **Radii** | `22px` cards, `28px` heroes, `30px` sheets | `16px` cards/heroes, `22px` sheets, `99px` pills |
| **Press Physics** | `AnimatedScale(0.97)` | Translates `(+3, +3)` into hard shadow |
| **Backdrop & Blur** | Drifting radial `AtmosphereBackground` + `BackdropFilter` | Flat solid canvas, zero blur, zero gradients |
| **Charts** | Gradient bars, blurred glow line | Flat saturated bars with `2.5px` ink outlines |

---

## 5. How Existing Settings Interact with Skins

1. **Theme (`AppThemeMode.dark` / `light`)**: Supported by every skin. Each skin defines both a dark and light palette in `SkinRegistry`.
2. **Accent Color**:
   * **Classic**: Uses the selected accent and its paired secondary gradient stop.
   * **Neobrutalism**: Maps Classic's default Lime (`#D4FF3A`) to Neobrutalism Yellow (`#FFE14D`); if the user picks any other accent color, it is applied as a flat saturated primary color for CTAs and active controls while keeping the multi-color `bentoPalette` for bento tiles.
3. **Typeface (`AppFontMode.dmSans` / `serif` / `mono`)**:
   * The default mode (`dmSans`) resolves to each skin's signature pairing (`DMSans` + `InstrumentSerif` for Classic; `BricolageGrotesque` for Neobrutalism).
   * Selecting `Serif` or `Mono` overrides the typeface globally across any skin.

---

## 6. How to Add a New Skin

Adding a new skin takes **4 steps** and requires no changes to feature screens:

### Step 1: Register the Skin ID
Add a new enum entry in `lib/core/theme/skin/app_skin.dart`:
```dart
enum AppSkinId {
  classic(...),
  neobrutalism(...),
  retroTerminal(
    id: 'retro_terminal',
    label: 'Retro Terminal',
    subtitle: 'Phosphor green, crisp 1px grid & mono type',
    previewColors: [
      Color(0xFF060B06),
      Color(0xFF0E1A0E),
      Color(0xFF39FF14),
      Color(0xFFFFB000),
    ],
  );
  ...
}
```

### Step 2: (Optional) Bundle Custom Fonts
Because `GoogleFonts.config.allowRuntimeFetching = false` is set in `lib/main.dart` for offline reliability:
1. Place `.ttf` files in `assets/fonts/`.
2. Declare the family in `pubspec.yaml` under `flutter.fonts`.
3. Update `AppTypography` in `lib/core/theme/app_typography.dart` if your skin uses a dedicated default font family.

### Step 3: Define the Skin in `SkinRegistry`
In `lib/core/theme/skin/skin_registry.dart`:
1. Add a `case AppSkinId.retroTerminal:` in `SkinRegistry.resolve(...)`.
2. Implement `_buildRetroTerminal({required bool dark, required Color accent, required AppFontMode font})` returning a complete `SpendSkin` for both light and dark modes.

### Step 4: (Optional) Component-Level Tweaks
All core widgets (`AppCard`, `GlowCard`, `AppButton`, `AppPill`, `AppToggle`, `SegmentedControl`, `AppSelect`, `AppBottomSheet`, `Pressable`, `EmptyState`, `MetricTile`, `MonthNavigator`, `OrbLauncher`, `RadialOrbitOverlay`, `_BottomNavBar`, `_OrbFab`, `_ToastOverlay`, and chart painters) already read `context.skin`. If your new skin introduces a unique layout behavior (like `bentoLayout` or `pressMovesIntoShadow`), add a boolean/numeric token to `SpendSkin` rather than checking `skin.id` directly inside feature screens.

---

## 7. Guidelines for Future UI Work

* **Never hardcode** raw `Color(0x...)`, `BoxShadow`, `BorderRadius`, or `BackdropFilter` in feature screens—always read `context.skin` and `context.spend`.
* Gate `BackdropFilter` behind `if (context.skin.useBlur)` and gradients behind `if (context.skin.useGradients)`.
* When placing text on top of saturated `bentoPalette` or `primary` surfaces, use `context.skin.bentoInk` / `context.skin.onPrimary` so contrast stays legible in both Light and Dark modes.
