---
title: "Accessibility and internationalisation: interfaces that work for every user and locale"
topic: "engineering/design/accessibility-i18n"
scope: "WCAG 2.2 conformance, keyboard and screen-reader support, desktop accessibility APIs, ICU messages, bidi, locale data and translation workflow"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://www.w3.org/WAI/WCAG22/quickref/
  - https://www.w3.org/International/
  - https://unicode.org/reports/tr35/
  - https://www.iana.org/time-zones
  - https://learn.microsoft.com/windows/apps/design/accessibility/accessibility
  - https://developer.apple.com/accessibility/
related:
  - references/engineering/design/ui-ux.md
  - references/languages/families/html-css-wasm.md
  - references/engineering/testing/testing.md
  - references/platforms/linux/desktop.md
---

# Accessibility and internationalisation

Accessibility is not a compliance appendix and internationalisation is not
translation. Both change the architecture: how text is stored, how layout
reflows, how focus moves, how dates and numbers are formatted, how much room a
label needs, and which APIs the application must expose so assistive technology
can read and drive it.

## When to use this page

- Building or reviewing any user-facing interface.
- Preparing a product for public procurement or a regulated market.
- Adding a second language, or fixing a layout that breaks in German.
- Making a desktop app readable by screen readers on Linux, Windows or macOS.
- Auditing keyboard access and focus behaviour.
- Handling dates, times, time zones, currencies or plural forms.

Visual design fundamentals: `references/engineering/design/ui-ux.md`. Testing method:
`references/engineering/testing/testing.md`.

## Contents

- [What conformance means](#what-conformance-means)
- [Semantics, names and roles](#semantics-names-and-roles)
- [Keyboard and focus](#keyboard-and-focus)
- [Screen readers by platform](#screen-readers-by-platform)
- [Desktop accessibility APIs](#desktop-accessibility-apis)
- [Visual accessibility](#visual-accessibility)
- [Testing with assistive technology](#testing-with-assistive-technology)
- [Internationalisation architecture](#internationalisation-architecture)
- [Messages, plurals and gender](#messages-plurals-and-gender)
- [Bidirectional text and scripts](#bidirectional-text-and-scripts)
- [Fonts, collation and search](#fonts-collation-and-search)
- [Dates, times and time zones](#dates-times-and-time-zones)
- [Numbers and currency](#numbers-and-currency)
- [Translation workflow](#translation-workflow)
- [Pre-release checklists](#pre-release-checklists)

## What conformance means

WCAG 2.2 is organised around four principles: content must be **perceivable**,
**operable**, **understandable** and **robust**. Each success criterion has a
level: A (minimum), AA (the usual legal and procurement baseline) and AAA
(enhanced, rarely required in full).

Criteria that commonly fail in real applications:

| Criterion | Level | Practical meaning |
| --- | --- | --- |
| 1.1.1 Non-text Content | A | Every image, icon and chart has a text alternative, or is marked decorative |
| 1.3.1 Info and Relationships | A | Headings, lists, tables and form labels exist in the accessibility tree, not only visually |
| 1.4.1 Use of Color | A | Colour is never the only carrier of meaning |
| 1.4.3 Contrast (Minimum) | AA | 4.5:1 for body text, 3:1 for large text |
| 1.4.11 Non-text Contrast | AA | 3:1 for UI components and graphical objects needed to understand content |
| 2.1.1 Keyboard | A | Every function is reachable by keyboard |
| 2.1.2 No Keyboard Trap | A | Focus can always leave a component |
| 2.4.3 Focus Order | A | Focus order preserves meaning and operability |
| 2.4.7 Focus Visible | AA | Keyboard focus is always visible |
| 2.4.11 Focus Not Obscured (Minimum) | AA | Sticky headers and overlays do not hide the focused control |
| 2.5.7 Dragging Movements | AA | Anything dragged has a non-drag alternative |
| 2.5.8 Target Size (Minimum) | AA | 24×24 CSS px minimum, or sufficient spacing |
| 3.3.1 Error Identification | A | Errors are described in text |
| 3.3.7 Redundant Entry | A | Do not ask for the same information twice in a flow |
| 3.3.8 Accessible Authentication (Minimum) | AA | No cognitive-function test without an alternative |
| 4.1.2 Name, Role, Value | A | Custom controls expose what they are and their state |

Native desktop applications are not websites, but the same outcomes apply.
Platform accessibility APIs and toolkit semantics are how you meet them.

## Semantics, names and roles

Every interactive element needs:

- **Name** — what it is ("Delete project", not "button").
- **Role** — button, checkbox, slider, tab, dialog, tree item.
- **State** — checked, expanded, selected, disabled, busy, invalid.
- **Value** — current text or numeric value where applicable.
- **Description** — optional help, not a duplicate of the name.

Rules:

- Use native controls where possible. A `<div>` with a click handler is not a
  button: it lacks keyboard activation, focus, role and state.
- When building a custom control, follow the ARIA Authoring Practices pattern
  exactly, including arrow-key behaviour and focus management.
- Icon-only buttons need an accessible name. Tooltips alone are not sufficient
  and are inaccessible to touch and keyboard-only users unless wired correctly.
- Group related controls with fieldsets/group roles and a legend/label.
- Announce dynamic changes that matter (errors, results, save status) through a
  live region or platform notification, without moving focus unexpectedly.
- Do not add `aria-label` that contradicts visible text; voice control users say
  what they see.

## Keyboard and focus

- Every action available by mouse is available by keyboard.
- Tab order follows visual order. Do not use positive `tabindex`.
- Focus is always visible, with at least a 2 px outline or equivalent that meets
  contrast against both the control and the background.
- Dialogs trap focus while open, restore it to the invoking control on close,
  and close on Escape unless the action is destructive and irreversible.
- Menus support arrow keys, Home/End, type-ahead and Escape.
- Lists and grids support arrow navigation and selection semantics.
- Provide documented shortcuts, and avoid overriding platform or assistive-tech
  shortcuts. On macOS, use Cmd where Windows and Linux use Ctrl.
- Offer a "skip to content" mechanism in long navigation surfaces.
- Do not rely on hover for discovering functionality; hover-only menus fail
  keyboard and touch users.

## Screen readers by platform

| Platform | Screen readers | Notes |
| --- | --- | --- |
| Windows | NVDA (free), JAWS (commercial), Narrator | Test with NVDA at minimum; UIA is the modern API |
| macOS | VoiceOver | Rotor navigation, VO keys; test native and web content |
| Linux | Orca | AT-SPI; behaviour varies by toolkit and desktop |
| Android | TalkBack | Compose semantics and content descriptions |
| iOS | VoiceOver | SwiftUI accessibility labels/traits |
| Web | Any of the above with a browser | The accessibility tree is what matters, not the DOM |

Screen-reader output depends on the toolkit's bridge. GTK, Qt and .NET each map
their widgets differently. A custom-drawn control with no accessibility object
is invisible to every screen reader regardless of how good it looks.

## Desktop accessibility APIs

| Platform | API | What to expose |
| --- | --- | --- |
| Linux | AT-SPI2 over D-Bus | Role, name, description, state, actions, text interface, relations |
| Windows | UI Automation (UIA); MSAA for legacy | Control type, name, AutomationProperties, patterns (Invoke, Value, Selection) |
| macOS | NSAccessibility | Role, label, value, actions, focused element, notifications |

Toolkit support:

- **GTK4** exposes accessible roles and properties; custom widgets need
  `GtkAccessible` implementations and `update_property` calls.
- **Qt 6** has a Qt Accessibility bridge. Set `accessibleName`,
  `accessibleDescription` and use standard widgets; custom `QWidget` painting
  needs a `QAccessibleInterface`.
- **WPF/WinUI** map controls to UIA automatically; set `AutomationProperties.Name`
  on custom content and use `AutomationPeer` for custom controls.
- **SwiftUI/AppKit** map standard views; add `accessibilityLabel`,
  `accessibilityValue`, `accessibilityHint` and traits.
- **Electron/Tauri/webview** rely on the browser's accessibility tree. Native
  menus and dialogs still need platform attention.

## Visual accessibility

- Contrast: 4.5:1 body text, 3:1 large text (≥24 px, or ≥18.66 px bold), 3:1 for
  meaningful icons and control boundaries.
- Do not convey status with red/green alone; add icon, text or pattern.
- Support text scaling to 200% without loss of content or function.
- Respect reduced motion and the OS high-contrast/forced-colours setting.
- Avoid flashing more than three times per second.
- Target size: at least 24×24 CSS px (WCAG 2.2 AA), 44×44 recommended for touch.
- Ensure focus indicators are visible on every background, including images and
  coloured headers.
- Caption and transcript any prerecorded media with speech; audio description
  for visual-only information.

## Testing with assistive technology

Automated scanners catch roughly a third of issues. Manual testing is required.

1. **Keyboard-only pass.** Unplug the mouse. Complete the core tasks. Note where
   focus disappears, where order is wrong, where a control cannot be reached.
2. **Screen-reader pass.** With NVDA or VoiceOver, read the main screen, navigate
   by headings/landmarks, operate the primary form, and confirm errors are
   announced.
3. **Zoom and reflow.** 200% text, 320 px width equivalent, and OS scaling at
   150%/200%.
4. **Forced colours/high contrast.** Check custom-painted controls, charts and
   focus rings.
5. **Reduced motion.** Confirm nothing essential depends on animation.
6. **Automated checks in CI.** axe-core for web; Accessibility Insights for
   Windows; `accerciser`/Orca for Linux spot checks. Treat violations as bugs,
   not as a separate backlog.

## Internationalisation architecture

Separate three things from the start:

- **Locale-sensitive formatting** (dates, numbers, currency, collation) — use
  the platform or ICU, never hand-rolled string concatenation.
- **Translatable strings** — externalised, with context for translators.
- **Layout** — flexible enough for text that grows 30–40% (more for German,
  Finnish and some CJK locales).

Do not build sentences by concatenating fragments. Word order differs, genders
differ, and punctuation moves.

```json
{
  "cart.items": "{count, plural, =0 {Your cart is empty} one {# item} other {# items}}",
  "file.deleted": "{name} was moved to the trash.",
  "invite.sent": "Invitation sent to {email}."
}
```

Use ICU MessageFormat (or the platform's equivalent) so translators receive a
complete message with placeholders, not a bag of words.

### Locale negotiation

- Determine locale from an explicit user setting first, then the OS locale, then
  a fallback.
- Support locale variants (`pt-BR` vs `pt-PT`, `zh-Hans` vs `zh-Hant`).
- Never infer language from country, or currency from language.
- Store the user's choice; do not re-detect on every launch.
- Provide a way to change language without reinstalling.

## Messages, plurals and gender

- Plural categories are language-specific: English has one/other; Polish has
  one/few/many/other; Arabic has zero/one/two/few/many/other. Use CLDR plural
  rules via ICU; never `if (count == 1)`.
- Ordinals differ too (`1st`, `2e`, `第1`). Use the platform's ordinal support.
- Gendered messages need variants or a neutral rewrite. Do not assume the user's
  gender from a name.
- Keep placeholders named (`{count}`, `{name}`), not positional, so translators
  can reorder them.
- Protect placeholders in the translation tool; a dropped `{name}` is a runtime
  bug in a language you may not test.
- Punctuation, quotation marks and spacing around punctuation differ by locale
  (French uses a narrow no-break space before `:` and `;`).

## Bidirectional text and scripts

- Set the base direction per paragraph, not per application. Use `dir="auto"`
  or the platform's bidi APIs.
- Isolate embedded user content (names, filenames, messages) with Unicode
  isolates (U+2066–U+2069) or markup, so an RTL name in an LTR sentence does not
  reorder the sentence.
- Mirror layout for RTL: navigation direction, back arrows, progress direction,
  and icon semantics that imply direction. Do not mirror logos, media controls,
  clocks or checkmarks.
- Numbers stay left-to-right within RTL text; use the bidi algorithm rather than
  manual reversal.
- Test with Arabic and Hebrew strings, including mixed Latin brand names.
- Avoid images containing text; if unavoidable, provide localised variants and
  alt text.

## Fonts, collation and search

- Bundle fonts with the scripts you support, or use a platform font stack with
  verified coverage. Missing glyphs render as boxes, which is a functional
  failure.
- CJK text needs appropriate line-breaking and font selection; do not apply
  Latin-only hyphenation.
- Sorting and searching must use locale-aware collation (ICU `Collator`), not
  byte order. "Å" sorts after "Z" in Swedish and near "A" in English.
- Case folding and accent handling differ; search should normalise deliberately
  and expose whether it is accent-sensitive.
- Turkish dotless/dotted i breaks naive `toLowerCase()` comparisons. Use
  locale-aware case mapping.
- Normalise Unicode input (NFC/NFKC) before comparing identifiers or filenames.

## Dates, times and time zones

- Store timestamps in UTC (or with an explicit offset). Store the user's time
  zone separately when the local time matters ("09:00 in the user's zone").
- Use the IANA time zone database identifiers (`Europe/Berlin`), not abbreviations
  like `CET`, and not fixed offsets.
- Format with the locale and the user's zone. `12/03/2026` is ambiguous; use a
  format that is unambiguous in context or a localized month name.
- Handle daylight-saving transitions explicitly: a local time can be nonexistent
  or occur twice. Scheduling code must define which occurrence it means.
- Durations are not dates. Use a duration type, and format with locale rules.
- Relative times ("3 minutes ago") need a reference point and should update or
  be replaced by an absolute time.
- Week start, weekend days and working days vary by locale and are not derivable
  from the language alone.

## Numbers and currency

- Format with locale rules: decimal comma vs point, thousands separators, digit
  grouping (Indian grouping is 2,2,3), and native digits where appropriate.
- Currency needs a code (`EUR`), not just a symbol; `$` is ambiguous across
  currencies.
- Do not do arithmetic on formatted strings. Keep numeric values typed and
  format at the boundary.
- Percentages, per-mille and measurement units follow locale conventions; offer
  metric/imperial conversion where the product is physical.
- Input parsing must accept the locale's decimal separator and reject ambiguity
  rather than guessing.

## Translation workflow

1. **Extract** strings with stable keys and context (screen, tone, max length,
   screenshot).
2. **Freeze** the source once the feature is complete; late string changes
   invalidate translations.
3. **Translate** by professional translators or a reviewed community, not by
   machine translation alone for user-facing product text.
4. **Review in context**, not in a spreadsheet.
5. **Pseudo-localise** before translation: replace characters with accented
   variants and expand strings 30–40% to expose truncation and hard-coded text.
6. **Test** the pseudo-locale and at least one real RTL locale on every platform.
7. **Track** missing keys at build time; a missing translation should fall back
   visibly in development, not silently ship an empty label.

Common traps: strings baked into images; concatenated sentences; date formats
hard-coded in tests; layout with fixed-width buttons; capitalisation rules
applied to translated text; sorting by translated strings when the domain
requires a stable order; and translation files merged with key collisions.

## Pre-release checklists

### Accessibility

- [ ] Keyboard-only completion of every core task.
- [ ] Visible focus on every interactive element.
- [ ] Accessible names, roles and states on custom controls.
- [ ] Screen-reader pass on the primary platform, and on the target platform if
      different.
- [ ] Contrast checked for text, icons, focus rings and disabled states.
- [ ] 200% text scaling and OS high-contrast mode tested.
- [ ] Reduced motion respected.
- [ ] Errors and status changes announced, not only shown.
- [ ] Automated accessibility check in CI with no new violations.

### Internationalisation

- [ ] No user-visible string is hard-coded in code or images.
- [ ] Messages use ICU plurals and named placeholders.
- [ ] Layout survives +40% text expansion and long compound words.
- [ ] RTL layout and bidi isolation tested with real content.
- [ ] Date, time, number and currency formatting uses locale data.
- [ ] Time zones stored as IANA identifiers; DST transitions handled.
- [ ] Collation and search are locale-aware.
- [ ] Fonts cover every supported script.
- [ ] Locale switching works without reinstall and persists.
- [ ] Pseudo-locale build passes on Linux, Windows and macOS.

## Related

- `references/engineering/design/ui-ux.md` — layout, states, theming and platform conventions.
- `references/languages/families/html-css-wasm.md` — semantic HTML and CSS for the web.
- `references/engineering/testing/testing.md` — manual and automated test strategy.
- `references/platforms/linux/desktop.md` — AT-SPI, portals and desktop integration.

## Sources

- <https://www.w3.org/WAI/WCAG22/quickref/>
- <https://www.w3.org/International/>
- <https://unicode.org/reports/tr35/>
- <https://www.iana.org/time-zones>
- <https://learn.microsoft.com/windows/apps/design/accessibility/accessibility>
- <https://developer.apple.com/accessibility/>

