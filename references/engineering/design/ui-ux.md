---
title: "UI/UX engineering: design systems, layout and platform-appropriate interfaces"
topic: "engineering/design/ui-ux"
scope: "Interface architecture, visual systems, states, theming, HiDPI and adapting one product across desktop platforms"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://learn.microsoft.com/windows/apps/design/
  - https://develop.kde.org/hig/
  - https://developer.gnome.org/hig/
  - https://developer.apple.com/design/human-interface-guidelines
  - https://m3.material.io/
  - https://www.w3.org/WAI/WCAG22/quickref/
related:
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/windows/application-frameworks.md
  - references/engineering/design/accessibility-i18n.md
  - references/languages/families/html-css-wasm.md
---

# UI/UX engineering

Interface work is engineering with a visual surface. The hard parts are not
choosing a colour: they are state ownership, layout under resizing and
localisation, keyboard and screen-reader parity, theme correctness, high-DPI
rendering, and deciding which platform conventions to follow so the app feels
native where it runs without becoming three different products.

## When to use this page

- Designing a new screen, flow or application shell.
- Reviewing a UI for layout, state coverage or platform fit.
- Building or adopting a design system and tokens.
- Adding dark mode, HiDPI support or window management.
- Deciding how much platform-specific UI a cross-platform app should have.

Accessibility and localisation mechanics: `references/engineering/design/accessibility-i18n.md`.
Toolkit-specific implementation: `references/platforms/linux/desktop-frameworks.md` and
`references/platforms/windows/application-frameworks.md`.

## Contents

- [Principles that survive redesigns](#principles-that-survive-redesigns)
- [Information architecture](#information-architecture)
- [Layout and type](#layout-and-type)
- [Colour, tokens and themes](#colour-tokens-and-themes)
- [Components and states](#components-and-states)
- [Forms and validation](#forms-and-validation)
- [Motion](#motion)
- [Windows, settings and multi-window apps](#windows-settings-and-multi-window-apps)
- [High-DPI and scaling](#high-dpi-and-scaling)
- [Platform conventions](#platform-conventions)
- [One product across platforms](#one-product-across-platforms)
- [Usability testing](#usability-testing)
- [Review checklist](#review-checklist)

## Principles that survive redesigns

1. **The interface answers three questions immediately:** where am I, what can I
   do here, and what just happened. Navigation, primary action and feedback.
2. **One primary action per view.** If two actions compete visually, the user
   chooses by guessing.
3. **State is visible.** Loading, empty, error, partial, offline and permission-
   denied are designed states, not exceptions to handle later.
4. **Recognition beats recall.** Show the current value, the available choices
   and the consequence of the action. Do not require memorising identifiers.
5. **Destructive actions are distinguishable and recoverable.** Confirm, undo,
   or both; never rely on colour alone.
6. **Density is a choice.** Desktop users tolerate more information per screen
   than mobile users, but not at the cost of target size or legibility.
7. **Respect the platform.** Menu placement, keyboard shortcuts, window
   controls and file dialogs have conventions; violating them makes the app feel
   broken even when it is not.

## Information architecture

Start with the objects users manipulate (documents, projects, messages, devices)
and the verbs they apply. Navigation should mirror that model, not the internal
module structure.

| Pattern | Use when | Cost |
| --- | --- | --- |
| Single window, primary view | One object type, one workflow | Poor for power users with many objects |
| Sidebar + detail | Many objects, frequent switching | Sidebar becomes a dumping ground |
| Tabs | Parallel documents, independent state | Tab explosion; ambiguous close behaviour |
| Master-detail with breadcrumb | Hierarchical content | Deep hierarchies hide context |
| Command palette | Expert acceleration | Not a substitute for discoverable UI |
| Wizard | Ordered, irreversible setup | Traps users who need to go back |

Rules: keep navigation depth under three where possible; make the current
location visible; preserve scroll position and selection when navigating back;
and never hide the only path to a feature behind hover.

## Layout and type

### Spacing scale

Use a small geometric or 4/8-based scale and stick to it: 4, 8, 12, 16, 24, 32,
48, 64. Arbitrary margins are how interfaces become subtly misaligned.

### Type scale

| Role | Typical desktop size | Notes |
| --- | --- | --- |
| Display | 32–40 px | Marketing or empty states, rarely chrome |
| H1 | 24–28 px | One per view |
| H2 | 18–20 px | Section headers |
| Body | 13–16 px | Platform-dependent; 14 px is a common desktop default |
| Caption | 11–12 px | Metadata only, never essential instructions |

Use the platform's font where it matters (Segoe UI Variable on Windows, Noto
Sans/Cantarell on Linux, SF Pro on macOS), or a bundled font with a complete
character set. A UI font without CJK or Cyrillic coverage breaks the moment the
product is localised.

Line length 45–75 characters for prose. Line height 1.4–1.6 for body text.
Never disable text scaling to make a layout fit.

### Resizing

Design at the minimum supported window size first. Test at 100%, 150% and 200%
scaling, with a long translated string, and with the window at 800×600. Layouts
that only work at the designer's viewport are not finished.

## Colour, tokens and themes

Define semantic tokens, not raw colours:

```css
:root {
  --color-bg: #ffffff;
  --color-surface: #f6f7f9;
  --color-text: #1b1f24;
  --color-text-muted: #5b6572;
  --color-accent: #2563eb;
  --color-danger: #b42318;
  --color-border: #d5dae1;
  --radius-control: 6px;
  --space-2: 8px;
  --space-3: 12px;
}

@media (prefers-color-scheme: dark) {
  :root {
    --color-bg: #14171c;
    --color-surface: #1c2027;
    --color-text: #e8eaed;
    --color-text-muted: #a7b0bb;
    --color-accent: #7aa2ff;
    --color-danger: #ff8a80;
    --color-border: #2c333d;
  }
}
```

Rules:

- Body text should reach at least 4.5:1 contrast; large text 3:1. Check
  interactive states too (hover, focus, disabled, selected).
- Do not encode meaning in hue alone. Pair with text, icon or shape.
- Dark mode is not an inverted light theme: reduce saturation, avoid pure black
  backgrounds, and re-check contrast for every token pair.
- Follow the OS theme by default, but allow an explicit override and remember it.
- Test with forced colours / high-contrast mode; custom-painted controls often
  disappear there.

## Components and states

A component is a contract: props, states, keyboard behaviour and accessibility
semantics. Document all of them.

Required states for any interactive component:

| State | What must be true |
| --- | --- |
| Default | Legible, target size met |
| Hover | Visible but not the only affordance |
| Focus | Clearly visible ring, not removed by CSS reset |
| Active/pressed | Immediate feedback |
| Disabled | Distinguishable from enabled, but still readable; explain why if non-obvious |
| Selected | Distinct from focus and hover |
| Loading | Does not shift layout; prevents double submission |
| Error | States the problem and the next action |

### Empty, loading and error states

- **Empty:** explain what would appear here and the action that creates it.
  "No results" is not an empty state; "No results for `foo`. Clear the filter."
  is.
- **Loading:** skeleton or spinner after ~200–300 ms; instant flashes are worse
  than nothing. Keep the layout stable.
- **Error:** what failed, what was preserved, what to do next, and a way to copy
  the diagnostic. Never expose a raw stack trace as the only message.
- **Offline/partial:** show what is available and what is stale.

## Forms and validation

- Label every field visibly; placeholders are not labels.
- Validate on submit and on blur, not on every keystroke (except for
  availability checks with a debounce).
- Put the error next to the field, describe how to fix it, and keep the entered
  value.
- Mark optional fields if most are required; mark required fields otherwise.
  Do not use asterisks without a legend.
- Group related fields; use the platform's native controls for dates, files and
  numbers where they exist.
- Never block paste. Never disable the submit button as the only validation
  signal; explain what is missing.
- Support keyboard-only completion and autofill.

## Motion

Motion explains change: where a panel came from, what expanded, what is now
selected. It should be fast (120–250 ms for small UI, up to 400 ms for large
transitions), interruptible and optional.

- Respect `prefers-reduced-motion` on the web and the OS animation setting on
  desktop.
- Do not animate essential content in a way that delays reading.
- Avoid parallax, autoplay video and continuous decorative animation in
  productivity tools.
- A loading animation is not a progress indicator unless it communicates actual
  progress.

## Windows, settings and multi-window apps

Desktop applications have window-management responsibilities that web apps do
not:

- Restore size, position and maximised state, but clamp to visible displays when
  the previous monitor is gone.
- Remember which document each window holds; do not funnel everything into one
  window silently.
- Provide a sensible minimum size and make the layout usable there.
- Support the platform's close/minimise/maximise behaviour, including
  "close to tray" if implemented, with an explicit preference.
- Handle multiple instances: focus the existing window or open a new document,
  per platform convention.
- Do not steal focus on background events.
- Settings belong in a dedicated surface, grouped by task, with search for large
  sets. Apply changes immediately where safe; otherwise offer Apply/Cancel and
  say what requires a restart.

## High-DPI and scaling

- Lay out in device-independent units, not physical pixels.
- Provide vector icons (SVG) or multiple raster densities; never upscale a
  16 px bitmap to 32 px.
- Test fractional scaling (125%, 150%) on Windows and Wayland; blurry text and
  one-pixel seams are the usual symptoms.
- Canvas/OpenGL/Vulkan content must query the actual scale factor and resize the
  drawable, not just the window.
- Do not hard-code font sizes in pixels in a toolkit that expects points.

## Platform conventions

| Concern | Windows | KDE Plasma | GNOME | macOS | Web |
| --- | --- | --- | --- | --- | --- |
| Primary menu | Menu bar or command bar in-window | Menu bar in-window, global menu optional | Header bar / hamburger | Global menu bar | Page header / nav |
| Window controls | Top right | Top right (Breeze) | Top right (Adwaita) | Top left (traffic lights) | Browser chrome |
| Accent | System accent colour | System accent / Breeze | Adwaita accent | System accent | Product accent |
| Dialogs | Modal, owner-centred | Modal, KDialog | Modal, Adwaita dialog | Sheet or modal | Modal / inline |
| Notifications | Toast + Action Center | Plasma notifications | GNOME notifications | Notification Center | Web Notifications |
| Shortcut modifier | Ctrl | Ctrl | Ctrl | Cmd | Ctrl/Cmd |
| File dialog | Common Item Dialog | KIO picker | GTK picker / portal | NSOpenPanel | `<input type=file>` |
| Settings | Settings app / registry-adjacent | System Settings module | GSettings/dconf | UserDefaults | localStorage/server |

Following the host convention is not a loss of brand identity. Brand belongs in
typography, colour accents and illustration; it does not belong in a reversed
close button or a menu that ignores the platform's global menu.

## One product across platforms

Three viable strategies:

1. **Platform-adaptive shell, shared core.** One codebase, but the navigation
   shell, menus and dialogs are implemented per platform. Highest quality, most
   work. Use when the app is a flagship desktop product.
2. **Unified custom UI.** One visual language everywhere (Flutter, Electron,
   Tauri with custom chrome). Consistent and cheaper, but it feels foreign on
   each OS. Acceptable for tools where the UI *is* the product identity (editors,
   creative tools, dashboards).
3. **Lowest-common-denominator native widgets.** One toolkit on all platforms.
   Cheapest, rarely excellent. Acceptable for utilities.

Whichever you choose, keep these shared: information architecture, terminology,
keyboard shortcuts where the platform allows, error messages, and data formats.
Vary: window chrome, menus, file dialogs, notification integration, and
platform-specific accelerators.

## Usability testing

Five users, task-based, think-aloud, is enough to find the major problems. Do
not ask "do you like it"; ask them to accomplish something and watch where they
hesitate.

Record: time to first action, wrong turns, verbal confusion, requests for help,
and recovery after an error. A usability finding is only actionable if it names
the screen, the task and the observed behaviour.

## Review checklist

- [ ] Every view has a single clear primary action.
- [ ] Empty, loading, error, offline and permission-denied states exist.
- [ ] Layout works at the minimum window size and at 200% scaling.
- [ ] Long translated strings do not clip or overlap.
- [ ] Contrast passes for text and for interactive states.
- [ ] Focus is visible and the tab order matches the visual order.
- [ ] Every icon-only control has an accessible name and a tooltip.
- [ ] Destructive actions are confirmed or undoable.
- [ ] Dark and light themes both use semantic tokens, not hard-coded colours.
- [ ] Platform menu, window controls and shortcuts follow the host convention.
- [ ] Settings changes state clearly whether they apply immediately.
- [ ] The UI remains usable with animation disabled.

## Related

- `references/engineering/design/accessibility-i18n.md` — conformance, screen readers, locale data.
- `references/platforms/linux/desktop-frameworks.md` — toolkit capabilities and limits.
- `references/platforms/windows/application-frameworks.md` — Fluent/WinUI conventions.
- `references/languages/families/html-css-wasm.md` — CSS layout and rendering on the web.

## Sources

- <https://learn.microsoft.com/windows/apps/design/>
- <https://develop.kde.org/hig/>
- <https://developer.gnome.org/hig/>
- <https://developer.apple.com/design/human-interface-guidelines>
- <https://m3.material.io/>
- <https://www.w3.org/WAI/WCAG22/quickref/>

