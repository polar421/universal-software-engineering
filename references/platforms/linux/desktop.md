---
title: "Linux desktop environments and integration"
topic: "platforms/linux/desktop"
scope: "KDE Plasma, GNOME, XFCE and Cinnamon behaviour, Wayland protocol support, portals, theming, HiDPI, shortcuts and shell configuration"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://kde.org/documentation/
  - https://developer.gnome.org/documentation/
  - https://docs.xfce.org/
  - https://wayland.app/protocols/
  - https://flatpak.github.io/xdg-desktop-portal/docs/
related:
  - references/platforms/linux/linux.md
  - references/platforms/linux/desktop-integration.md
  - references/platforms/linux/desktop-frameworks.md
  - references/engineering/design/ui-ux.md
---

# Linux desktop environments and integration

A Linux desktop is a compositor, a shell, a settings daemon, a notification
service, a portal backend and a toolkit theme, usually assembled by a desktop
environment. The same application can look native on Plasma, foreign on GNOME,
and broken on a wlroots compositor without a line of code changing.

This page covers the desktop layer: how Plasma, GNOME, XFCE and Cinnamon differ,
which Wayland protocols and portals actually carry application behaviour, and
how to make scaling, shortcuts, theming and the shell cooperate. Toolkit
selection is in `linux/desktop-frameworks.md`; the files an application installs
are in `linux/desktop-integration.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Desktop environments compared](#desktop-environments-compared)
- [KDE Plasma](#kde-plasma)
- [GNOME](#gnome)
- [XFCE, Cinnamon and MATE](#xfce-cinnamon-and-mate)
- [Wayland protocols that matter](#wayland-protocols-that-matter)
- [Portals in practice](#portals-in-practice)
- [Theming across toolkits](#theming-across-toolkits)
- [HiDPI and fonts](#hidpi-and-fonts)
- [Tray, shortcuts and clipboard](#tray-shortcuts-and-clipboard)
- [Fish shell for development](#fish-shell-for-development)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- An application looks or behaves differently on Plasma, GNOME and XFCE.
- A tray icon, global shortcut, notification or file dialog does not work on
  Wayland.
- You need to set defaults for a desktop environment non-interactively, for a
  provisioning script or a test machine.
- Text or UI is the wrong size on a HiDPI display.
- Read `linux/desktop-frameworks.md` when choosing GTK, Qt, Kirigami or a
  non-native toolkit.
- Read `linux/desktop-integration.md` when writing the `.desktop` file, icons
  and D-Bus calls an application ships.

## Desktop environments compared

| Environment | Toolkit | Compositor | Default session | Typical distributions | Extension model |
| --- | --- | --- | --- | --- | --- |
| KDE Plasma | Qt 6 / KDE Frameworks 6 | KWin | Wayland (Plasma 6) | CachyOS, Manjaro, openSUSE, EndeavourOS | KWin scripts, Plasma applets, services |
| GNOME | GTK 4 / libadwaita | Mutter | Wayland | Fedora Workstation, Ubuntu, Debian | Shell extensions (JavaScript) |
| XFCE | GTK 3 | Xfwm4 | X11 | Mint XFCE, Debian XFCE, Alpine | Panel plugins, settings via xfconf |
| Cinnamon | GTK 3 (with forks) | Muffin | X11 | Linux Mint | Cinnamon applets, extensions, desklets |
| MATE | GTK 3 | Marco | X11 | Mint MATE, Ubuntu MATE | Panel applets, MATE components |

Distribution defaults are a packaging decision, not a technical law: Arch and
NixOS install no desktop unless asked, Debian's default task is GNOME, Ubuntu
ships a customised GNOME, Fedora Workstation ships GNOME, openSUSE's installer
offers Plasma and GNOME, and Mint defaults to Cinnamon.

## KDE Plasma

Plasma 6 is built on Qt 6 and KDE Frameworks 6, with KWin as the compositor and
Wayland as the primary session. Verify the line before relying on a detail:

```bash
plasmashell --version
kwin_wayland --version
qdbus6 org.kde.KWin /KWin supportInformation | head -20
```

Configuration lives in `~/.config/*rc` files and is exposed through KConfig.
The command-line tools are the reliable way to change a setting from a script
because they notify running services:

```bash
kreadconfig6 --file kwinrc --group Windows --key FocusPolicy
kwriteconfig6 --file kwinrc --group Windows --key FocusPolicy ClickToFocus
qdbus6 org.kde.KWin /KWin reconfigure
```

KWin scripts are QML packages installed with `kpackagetool6`; enabling one is a
config write plus a reconfigure:

```bash
kpackagetool6 --type KWin/Script --install ./my-effect
kwriteconfig6 --file kwinrc --group Plugins --key my-effectEnabled true
qdbus6 org.kde.KWin /KWin reconfigure
```

Plasma integrates through several frameworks an application may use directly:

| Framework | Purpose |
| --- | --- |
| KConfig / KConfig XT | Typed settings with defaults and migration |
| KIO | Network-transparent file access, trash, remote URLs |
| Kirigami | Convergent Qt Quick components for desktop and mobile |
| KNotification | Notifications with actions and persistence |
| KGlobalAccel | Global shortcuts, including Wayland through the portal |
| KWallet | Secret storage (often backed by the Secret Service) |

On Wayland, KWin enforces focus-stealing prevention: an application cannot raise
its own window without an activation token. Toolkits request one when the user
launches the app or clicks a notification; a background process that pops a
window uninvited will not get focus. Design the flow so the window appears in
response to a user action.

## GNOME

GNOME Shell runs as a Wayland compositor with Mutter, uses GTK 4 and libadwaita
for applications, and exposes settings through GSettings schemas.

```bash
gnome-shell --version
gsettings get org.gnome.desktop.interface color-scheme
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
gsettings set org.gnome.desktop.interface text-scaling-factor 1.25
gsettings list-keys org.gnome.desktop.interface
```

Extensions are JavaScript packages installed under
`~/.local/share/gnome-shell/extensions/` and managed with `gnome-extensions`.
They run inside the shell process, so a broken extension can break the session;
test with extensions disabled before blaming the application.

```bash
gnome-extensions list
gnome-extensions enable appindicatorsupport@rgcjonas.gmail.com
```

libadwaita applications follow the system accent colour and light/dark
preference. They intentionally do not honour arbitrary GTK themes, so a
third-party theme that recolours GTK 3 applications will not apply to them.
Provide a dark variant through the standard preference rather than shipping a
custom theme.

GNOME has no legacy system tray. StatusNotifierItem icons require the
AppIndicator extension; without it, applications that only implement a tray
icon appear to have no UI. A modern application should remain usable with its
main window alone.

## XFCE, Cinnamon and MATE

XFCE is GTK 3 with Xfwm4 and X11; its Wayland session is incomplete and not the
default on most distributions. Settings are stored in Xfconf:

```bash
xfconf-query -c xfwm4 -p /general/theme
xfconf-query -c xfwm4 -p /general/theme -s Greybird
xfce4-settings-manager
```

Cinnamon uses Muffin on X11 with its own settings daemon and prefers GTK 3
applications with traditional menus. MATE continues the GNOME 2 model with
Marco and GTK 3. Both support StatusNotifierItem through their panels, and both
have less complete portal and fractional-scaling support than Plasma or GNOME.

For an application targeting "Linux desktop" broadly, test on at least one
Qt/KDE environment, one GNOME environment and one GTK/X11 environment. Testing
only on the developer's Plasma desktop hides GNOME's tray, focus and theming
differences.

## Wayland protocols that matter

Wayland is a protocol family: `wayland.xml` plus `wayland-protocols` and
compositor-specific extensions. A client can only use globals the compositor
advertises. `wayland-info` lists them for the current session.

| Protocol | Status | What it enables | Caveat |
| --- | --- | --- | --- |
| `xdg-shell` | stable, core | Top-level windows, popups, positioning hints | Compositor controls placement |
| `xdg-decoration` | unstable | Negotiate client-side vs server-side decorations | Compositor may refuse CSD |
| `xdg-activation` | stable | Activation tokens for focus | Required for legitimate raise/focus |
| `xdg-output` | stable | Output geometry and logical size | Needed for multi-monitor placement |
| `fractional-scale-v1` | stable | Non-integer scaling factors | Toolkit must opt in; older apps are blurry |
| `viewporter` | stable | Scale/crop surfaces | Common for games and video |
| `cursor-shape-v1` | stable | Named cursor shapes | Avoids shipping cursor themes |
| `relative-pointer` | stable | Relative motion for games and 3D | Must be paired with pointer constraints |
| `pointer-constraints` | stable | Lock/confine the pointer | Requires user consent in some compositors |
| `idle-inhibit` | stable | Prevent idle/screen lock | Video players, presentation tools |
| `text-input-v3` | stable | Input method editor support | IME quality varies by compositor |
| `layer-shell` | wlroots extension | Panels, overlays, wallpapers | GNOME does not implement it |
| `wlr-screencopy` | wlroots extension | Screen capture | Use the ScreenCast portal for portability |
| `linux-dmabuf` | stable | Zero-copy GPU buffers | Driver and format negotiation required |

Rules that follow from the protocol design:

- Do not position windows absolutely. Use `xdg-shell` hints and let the
  compositor decide; a "remember window position" feature cannot be implemented
  portably.
- Do not grab input globally. Use the GlobalShortcuts portal.
- Do not capture the screen with X11 APIs. Use the ScreenCast portal and
  PipeWire.
- Handle scale changes at runtime (`wl_surface.enter`/`preferred_buffer_scale`),
  not only at startup.
- Test with both integer and fractional scaling.

## Portals in practice

Portals are D-Bus interfaces implemented by `xdg-desktop-portal` and a backend
for the current desktop. They exist so sandboxed applications can reach user
resources with consent. Unsandboxed applications can call them too, and should
when they want the user's configured behaviour.

The portal set covers file dialogs, opening URIs, screenshots, screen casting,
global shortcuts, notifications, secrets, settings, background execution and
inhibit. The interface names and failure behaviour are listed in
`references/platforms/linux/linux.md`; the desktop-specific part is which
backend is installed and how it presents consent.

Read the desktop's colour-scheme preference through the Settings portal:

```bash
gdbus call --session --dest org.freedesktop.portal.Desktop \
  --object-path /org/freedesktop/portal/desktop \
  --method org.freedesktop.portal.Settings.Read \
  org.freedesktop.appearance color-scheme
```

The reply is a variant: `0` no preference, `1` prefer dark, `2` prefer light.
This is the portable signal; reading a GNOME schema or a KDE config file works
only on that desktop.

Portal failures are usually backend failures:

```bash
systemctl --user status xdg-desktop-portal
systemctl --user status xdg-desktop-portal-gtk
systemctl --user status xdg-desktop-portal-kde
```

If a Flatpak application's file dialog never appears, check
`flatpak permission-show <app-id>` and which backend is installed. A missing
backend silently degrades to no dialog or to access denied.

## Theming across toolkits

Qt and GTK have separate theme systems; a "Linux theme" is usually two themes
plus a settings bridge.

| Toolkit | Mechanism | Notes |
| --- | --- | --- |
| GTK 3 | `GTK_THEME`, `~/.config/gtk-3.0/settings.ini`, theme packages | Widely themed by distributions |
| GTK 4 | `GTK_THEME` for debugging, libadwaita preferences | libadwaita apps ignore third-party themes |
| Qt 6 Widgets | `QStyle`, platform theme plugin | Uses Breeze on Plasma, Fusion elsewhere |
| Qt 6 Quick | Controls style, palette | Follows the platform theme when configured |
| Flatpak | Runtime themes + portal settings | Host themes need the matching extension |

On Plasma, Qt applications get Breeze and the system palette through the `kde`
platform theme. On GNOME, `qt6ct` (or `qt5ct`) provides a bridge:

```bash
QT_QPA_PLATFORMTHEME=qt6ct qt6ct
```

Set the environment variable in the session, not only in a shell, if GUI apps
launched from the menu should see it. On Wayland, do not force
`QT_QPA_PLATFORMTHEME=gtk3`; the GTK platform theme is incomplete and can break
dialogs.

Do not ship a custom theme as the only way to make an application legible. Use
the system palette by default, respect the light/dark preference, and provide a
high-contrast path. Users configure their desktop for accessibility reasons as
often as aesthetic ones.

## HiDPI and fonts

Scaling has three separate knobs: the compositor's output scale, the toolkit's
scale factor, and the font DPI. Changing all three at once produces oversized
UI and clipped dialogs.

```bash
# Inspect
gsettings get org.gnome.desktop.interface text-scaling-factor
gsettings get org.gnome.mutter experimental-features
echo "$GDK_SCALE $GDK_DPI_SCALE $QT_SCALE_FACTOR"

# Integer scaling for GTK (debug/per-app, prefer the compositor setting)
GDK_SCALE=2 ./app

# Text-only scaling for GTK
GDK_DPI_SCALE=1.25 ./app

# Qt per-application override
QT_SCALE_FACTOR=1.5 ./app
```

On Wayland, leave toolkit scale factors at `1` and let the compositor tell the
toolkit the scale. A per-application `GDK_SCALE=2` on a 1.5-scaled output makes
the window enormous. On X11 with mixed-DPI monitors, there is no clean
per-monitor scaling; prefer a Wayland session or set a single global scale.

Fonts are resolved by fontconfig:

```bash
fc-match sans-serif
fc-match "Noto Sans:lang=ja"
fc-list : family | sort -u | head
fc-cache -f -v
```

Install user fonts in `~/.local/share/fonts/` and system fonts in
`/usr/share/fonts/`. A missing glyph is usually a missing font package, not an
application bug; `fc-match` shows which font actually satisfies a pattern.
Applications should use font-relative sizes and let the toolkit scale, not
hard-code pixel sizes.

## Tray, shortcuts and clipboard

**Tray.** The modern protocol is StatusNotifierItem (SNI), published on the
session bus and watched by `org.kde.StatusNotifierWatcher`. Plasma, XFCE,
Cinnamon and MATE support it; GNOME needs the AppIndicator extension. Legacy
XEmbed icons only work under X11 and only with a compatibility bridge. If a tray
icon is essential, also provide a normal window or menu entry.

**Global shortcuts.** X11 allows a client to grab a key combination. Wayland
does not; the compositor owns input. Use the GlobalShortcuts portal, or integrate
with the desktop's shortcut service (KGlobalAccel on Plasma). Document that the
user may need to approve the shortcut.

On GNOME, a custom shortcut can be created non-interactively:

```bash
gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings \
  "['/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/']"
BASE=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$BASE name 'Terminal'
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$BASE command 'kgx'
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$BASE binding '<Control><Alt>t'
```

**Clipboard.** Wayland clipboard content is mediated by the compositor and tied
to the source client's lifetime. `wl-copy` keeps a background process alive so
the content survives the command; `xclip` works only under X11 or XWayland.

```bash
printf 'text' | wl-copy
wl-paste
wl-paste --watch ./handle-clipboard
```

**Notifications.** `notify-send` speaks the `org.freedesktop.Notifications`
interface; the daemon decides presentation. Actions and persistence are
implementation-specific, so do not rely on a notification as the only channel
for a critical message.

```bash
notify-send --app-name="Build" --icon=utilities-terminal \
  --urgency=normal "Build finished" "All 214 tests passed"
```

## Fish shell for development

Fish is a modern interactive shell with sensible defaults, but it is not
POSIX-compatible: `export FOO=bar` is a syntax error, `$status` replaces `$?`,
and command substitution uses parentheses. Scripts meant to run under `sh`
must not use Fish syntax.

```fish
# ~/.config/fish/config.fish
fish_add_path ~/.cargo/bin ~/.local/bin
set -Ux EDITOR nvim
set -Ux RUST_BACKTRACE 1
abbr --add gs git status
abbr --add ga git add
abbr --add gc git commit
```

```fish
# A function with argument handling
function mkcd --description 'create and enter a directory'
    mkdir -p $argv[1]; and cd $argv[1]
end

status is-interactive; and set -g fish_greeting ''
command -q direnv; and direnv hook fish | source
```

Universal variables (`set -U`) persist in
`~/.config/fish/fish_variables`; they are per-user, not per-project. For
project-specific environment, use `direnv` or a `.env` loader rather than
universal variables, which leak between projects. Debug startup with
`fish --no-config` and `fish_trace=1 fish -c 'true'`.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| App has no tray icon on GNOME | GNOME does not implement a tray | Use StatusNotifierItem and install the AppIndicator extension; provide a window fallback |
| Global hotkey does nothing on Wayland | No global input access | Use the GlobalShortcuts portal or desktop shortcut service |
| Window opens behind others | Focus stealing prevention; no activation token | Launch from a user action or use the activation API |
| App is blurry on a 150% display | Toolkit does not support fractional scaling | Enable `fractional-scale-v1` support; update the toolkit; avoid bitmap scaling |
| UI is tiny only in Qt apps | Missing platform theme / scale env | Set `QT_QPA_PLATFORMTHEME` and remove conflicting `QT_SCALE_FACTOR` |
| File dialog missing in Flatpak | Portal backend missing or permission denied | Install `xdg-desktop-portal-gtk`/`-kde`; check `flatpak permission-show` |
| GNOME extension breaks the session | Extension runs in the shell process | Disable extensions, bisect, check `journalctl --user -b` |
| Dark mode ignored by a GTK 4 app | libadwaita ignores third-party themes | Use the standard colour-scheme preference; ship a dark stylesheet |
| Notification actions do nothing | Daemon does not support actions | Provide an in-app action; notifications are best-effort |
| `wl-copy` content disappears | Source process exited | Use `wl-copy` normally (it forks), or a clipboard manager |
| Fish script fails in CI | Fish is not POSIX sh | Write the script for `sh`/`bash`, or invoke `fish script.fish` explicitly |
| Plasma settings change has no effect | Service did not reload config | `qdbus6 org.kde.KWin /KWin reconfigure` or restart the relevant service |

## Verification

Check the session type, the desktop and the portal backends before debugging an
integration:

```bash
echo "$XDG_CURRENT_DESKTOP $XDG_SESSION_TYPE"
plasmashell --version 2>/dev/null || gnome-shell --version
wayland-info | grep -E 'interface|name' | head -40
systemctl --user --no-pager status xdg-desktop-portal
busctl --user list | grep -E 'StatusNotifier|portal'
```

A desktop integration is verified when the behaviour is observed in the target
session: the tray icon appears after login, the shortcut fires while another
window has focus, the file dialog opens from inside the sandbox, and the window
is legible at the configured scale. A successful build proves none of these.

## Sources

- KDE documentation: <https://kde.org/documentation/>; KDE Frameworks:
  <https://develop.kde.org/products/frameworks/>.
- GNOME developer documentation: <https://developer.gnome.org/documentation/>;
  libadwaita: <https://gnome.pages.gitlab.gnome.org/libadwaita/doc/>.
- XFCE docs: <https://docs.xfce.org/>.
- Wayland protocols and compositor support:
  <https://wayland.app/protocols/>.
- xdg-desktop-portal documentation:
  <https://flatpak.github.io/xdg-desktop-portal/docs/>.
- Fish shell documentation: <https://fishshell.com/docs/current/>.

## Related

- `references/platforms/linux/desktop-frameworks.md` — choosing GTK, Qt, Kirigami or a
  cross-platform toolkit for a Linux desktop application.
- `references/platforms/linux/desktop-integration.md` — `.desktop` entries, icons, MIME
  types and the D-Bus calls behind them.
- `references/engineering/design/ui-ux.md` — layout, typography and theme design that works
  across environments.
- `references/engineering/design/accessibility-i18n.md` — keyboard navigation, screen
  readers and localisation requirements.
