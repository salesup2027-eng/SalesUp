# SalesUp branding (apply in every phase)

Source of truth: the "SalesUp brand" design system (https://claude.ai/artifact/YPJCNaeyfgi9qe4bs9NYis). In code, everything comes from `lib/core/theme.dart` (`Brand` colours, `buildTheme`, font families) and `lib/core/brand_mark.dart` (`SalesUpMark`). Never hard-code other colours or fonts in widgets; read them from `Theme.of(context)`.

## Logo
- Mark = follow-up loop (green open circle with arrow head) around an amber up-arrow. Widget: `SalesUpMark(size:, reversed:)`; files in the design system (Logos).
- The arrow always points up, also in Arabic/RTL. Clear space = arrow height; minimum 24 px.
- Launcher icon: adaptive icon created by `tool/ensure_android.sh` (background #0B6E4F, vector foreground, monochrome for Android 13 themed icons).

## Colour (light / dark)
| Role | Light | Dark | Theme slot |
|---|---|---|---|
| brand | #0B6E4F | #3DBE8B | `colorScheme.primary` |
| brand-strong | #084E38 | #6FD3A9 | `onPrimaryContainer` |
| brand-tint (mint) | #E8F3EE | #12291F | `primaryContainer` |
| growth (amber, graphics only) | #E8A317 | #F2B640 | `Brand.amber` |
| growth-text | #8A5A00 | #F2B640 | `colorScheme.tertiary` |
| ink / ink-muted | #0F1F1A / #43524C | #EAF2EE / #A9BAB2 | `onSurface` / `onSurfaceVariant` |
| surface / page | #FFFFFF / #F4F7F5 | #0F1A16 / #16231E | `surface` / `scaffoldBackgroundColor` |
| danger (OVERDUE) | #B3261E | #FF8A80 | `colorScheme.error` |
Amber is never text on light backgrounds. Status colour always comes with a word or icon.

## Type
- Space Grotesk (`fontDisplay`): screen titles, headlines (titleLarge and up).
- Inter (`fontText`): all UI and body text.
- IBM Plex Sans Arabic (`fontArabic`): Arabic, set as the fallback of every style.
- Fonts are bundled in `assets/fonts/` (SIL OFL; `tool/fetch_fonts.sh` re-downloads them). Minimum text 12 px.

## Shape and touch
- Radius 12 for buttons, inputs, cards, toggles; 20 for sheets and dialogs; FAB 16.
- Touch targets ≥ 48 px. Navigation and actions = large tiles (Home shortcut tiles, quick-add sheet: 48 dp mint icon square + label). Choosing a value = chips (FilterChip for multi-select filters, ChoiceChip for sort) or a SegmentedButton for 2–3 fixed options (Follow-ups queues, AR/EN dictation in Phase 2). Never use big tiles to pick a value.
- App shell: bottom bar (Home · Customers · centre "+" · Follow-ups · Reports), 80 dp, mint pill on the selected tab; the "+" opens the quick-add sheet (`lib/features/quick_add/quick_add.dart`; later phases append `QuickAction`s). Settings live behind the profile button on Home.
- Only one gradient in the app: the Home summary card (`heroGradient`). Other cards are flat white with a 1 dp outline (CardTheme).
- Numbers use tabular figures (`tabular()`); Arabic screens use Western digits 0–9 (`arabicNativeDigits` in main.dart).
- RTL: only `EdgeInsetsDirectional` / `AlignmentDirectional` / `PositionedDirectional`; phone numbers wrapped with `ltr()`.
- Icons: Material rounded/outlined line icons, `onSurface` or `primary`.

## Voice
Short, practical, action first ("Add customer", "Log follow-up"); exact numbers and dates; no blame. Arabic written natively. Tagline: "Follow up. Close more." / "تابع أكثر، بِع أكثر."
