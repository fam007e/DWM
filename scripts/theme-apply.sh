#!/bin/bash
# theme-apply.sh — Apply the active theme from themes.toml to all apps.
#
# Called automatically by DWM on config reload (SIGUSR1 / file save).
# Can also be run manually: theme-apply.sh
#
# Updates: alacritty · ghostty · rofi · GTK3/4/2 · Qt (qt5ct/qt6ct) · XSETTINGS

set -euo pipefail

# ── Concurrency Lock ───────────────────────────────────────────────────────────
# Same lock file dwm-settings-theme and dwm-session-launch guard:
# $runtime_base/dwm-theme-apply.lock, with runtime_base = XDG_RUNTIME_DIR
# (or /tmp/dwm-$UID when unset) so every writer serializes against the others.
RUNTIME_BASE="${XDG_RUNTIME_DIR:-/tmp/dwm-$UID}"
LOCK_FILE="$RUNTIME_BASE/dwm-theme-apply.lock"
[ -d "$RUNTIME_BASE" ] || { umask 077; mkdir -p -- "$RUNTIME_BASE"; }
exec 200>"$LOCK_FILE"
if ! flock -n 200; then
    flock -w 3 200 || exit 0
fi

THEMES_FILE="${THEMES_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/dwm/themes.toml}"

# ── Skip integration writes if dwm-settings-theme transaction is pending ──────
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
TX_FILE="$STATE_HOME/dwm/appearance/integration-transaction"
SUPPRESS_FILE="$STATE_HOME/dwm/appearance/integration-suppress"
if [[ -f "$TX_FILE" ]]; then
    read -r _tx_hash _tx_state < "$TX_FILE" 2>/dev/null || true
    if [[ "${_tx_state:-}" == "pending" ]]; then
        # An atomic transaction is currently preparing its own staged integration outputs
        exit 0
    fi
fi
if [[ -f "$THEMES_FILE" && -f "$SUPPRESS_FILE" ]]; then
    _curr_hash=$(sha256sum "$THEMES_FILE" | awk '{print $1}')
    _suppress_hash=$(cat "$SUPPRESS_FILE" 2>/dev/null || true)
    if [[ "$_curr_hash" == "$_suppress_hash" ]]; then
        exit 0
    fi
fi
if [[ ! -f "$THEMES_FILE" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    if [[ -n "${DWM_DATA_DIR:-}" && -f "$DWM_DATA_DIR/config/themes.toml" ]]; then
        THEMES_FILE="$DWM_DATA_DIR/config/themes.toml"
    elif [[ -f "${XDG_DATA_HOME:-$HOME/.local/share}/dwm/config/themes.toml" ]]; then
        THEMES_FILE="${XDG_DATA_HOME:-$HOME/.local/share}/dwm/config/themes.toml"
    elif [[ -f "$SCRIPT_DIR/../config/themes.toml" ]]; then
        THEMES_FILE="$SCRIPT_DIR/../config/themes.toml"
    else
        echo "theme-apply: themes.toml not found at $THEMES_FILE" >&2
        exit 1
    fi
fi

# ── Minimal TOML section reader ───────────────────────────────────────────────
# toml_get SECTION KEY FILE — prints the value or empty string
toml_get() {
    local section="$1" key="$2" file="$3"
    awk -v sec="[$section]" -v key="$key" '
        /^\[/ { in_sec = ($0 == sec) }
        in_sec && $0 ~ "^[[:space:]]*" key "[[:space:]]*=" {
            sub(/^[^=]*=[[:space:]]*/, "")
            gsub(/"/, "")
            gsub(/[[:space:]]+#.*$/, "")  # strip inline comments (not # in hex colors)
            sub(/[[:space:]]+$/, "")
            print; exit
        }
    ' "$file"
}

# ── Read active theme name ────────────────────────────────────────────────────
THEME_NAME="$(toml_get "active" "theme" "$THEMES_FILE")"
if [[ -z "$THEME_NAME" ]]; then
    echo "theme-apply: no [active] theme set in $THEMES_FILE" >&2
    exit 1
fi

SECTION="theme.$THEME_NAME"

# ── Helper: read a value from the active theme section ───────────────────────
theme_get() {
    toml_get "$SECTION" "$1" "$THEMES_FILE"
}

# ── Read all theme values ─────────────────────────────────────────────────────
TERM_BG="$(theme_get term_bg)"
TERM_FG="$(theme_get term_fg)"
TERM_CURSOR="$(theme_get term_cursor)"
TERM_C0="$(theme_get term_color0)"
TERM_C1="$(theme_get term_color1)"
TERM_C2="$(theme_get term_color2)"
TERM_C3="$(theme_get term_color3)"
TERM_C4="$(theme_get term_color4)"
TERM_C5="$(theme_get term_color5)"
TERM_C6="$(theme_get term_color6)"
TERM_C7="$(theme_get term_color7)"
TERM_C8="$(theme_get term_color8)"
TERM_C9="$(theme_get term_color9)"
TERM_C10="$(theme_get term_color10)"
TERM_C11="$(theme_get term_color11)"
TERM_C12="$(theme_get term_color12)"
TERM_C13="$(theme_get term_color13)"
TERM_C14="$(theme_get term_color14)"
TERM_C15="$(theme_get term_color15)"

GHOSTTY_THEME="$(theme_get ghostty_theme)"
ROFI_THEME="$(theme_get rofi_theme)"

DARK_MODE="$(theme_get dark_mode)"
[[ "$DARK_MODE" != "false" ]] && DARK_MODE="true"  # default to dark if unset

NORM_BG="$(theme_get normbgcolor)"
NORM_FG="$(theme_get normfgcolor)"
NORM_BORDER="$(theme_get normbordercolor)"
SEL_BG="$(theme_get selbgcolor)"
SEL_FG="$(theme_get selfgcolor)"
SEL_BORDER="$(theme_get selbordercolor)"

[[ -z "$NORM_BG" ]] && NORM_BG="$TERM_BG"
[[ -z "$NORM_FG" ]] && NORM_FG="$TERM_FG"
[[ -z "$NORM_BORDER" ]] && NORM_BORDER="$TERM_C8"
[[ -z "$SEL_BG" ]] && SEL_BG="$TERM_C0"
[[ -z "$SEL_FG" ]] && SEL_FG="$TERM_FG"
[[ -z "$SEL_BORDER" ]] && SEL_BORDER="$TERM_CURSOR"


# ══════════════════════════════════════════════════════════════════════════════
# ALACRITTY — write ~/.config/alacritty/active-theme.toml
# ══════════════════════════════════════════════════════════════════════════════
ALACRITTY_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/alacritty"
if [[ -d "$ALACRITTY_DIR" ]]; then
    cat > "$ALACRITTY_DIR/active-theme.toml" <<EOF
# Auto-generated by theme-apply.sh — do not edit manually.
# Change the theme in ~/.config/dwm/themes.toml instead.

[colors.primary]
background = '$TERM_BG'
foreground = '$TERM_FG'

[colors.cursor]
text   = '$TERM_BG'
cursor = '$TERM_CURSOR'

[colors.normal]
black   = '$TERM_C0'
red     = '$TERM_C1'
green   = '$TERM_C2'
yellow  = '$TERM_C3'
blue    = '$TERM_C4'
magenta = '$TERM_C5'
cyan    = '$TERM_C6'
white   = '$TERM_C7'

[colors.bright]
black   = '$TERM_C8'
red     = '$TERM_C9'
green   = '$TERM_C10'
yellow  = '$TERM_C11'
blue    = '$TERM_C12'
magenta = '$TERM_C13'
cyan    = '$TERM_C14'
white   = '$TERM_C15'
EOF

    # Ensure alacritty.toml imports active-theme.toml (add if missing)
    if [[ -f "$ALACRITTY_DIR/alacritty.toml" ]]; then
        if ! grep -q "active-theme.toml" "$ALACRITTY_DIR/alacritty.toml"; then
            # Insert active-theme.toml as first import entry
            sed -i 's|^\(import = \[\s*\)|\1\n  "~/.config/alacritty/active-theme.toml",|' \
                "$ALACRITTY_DIR/alacritty.toml"
        fi
        # Replace any existing theme import line to point to active-theme.toml
        # (removes old theme-specific imports, keeps keybinds import)
        sed -i 's|"~/.config/alacritty/[^k][^"]*\.toml"|"~/.config/alacritty/active-theme.toml"|g' \
            "$ALACRITTY_DIR/alacritty.toml"
        # Collapse duplicate active-theme imports left by earlier insert+replace runs
        if [[ -f "$ALACRITTY_DIR/alacritty.toml" ]] &&
            (( $(grep -c "active-theme.toml" "$ALACRITTY_DIR/alacritty.toml" || true) > 1 )); then
            awk '/active-theme\.toml/ { if (seen++) next } { print }' \
                "$ALACRITTY_DIR/alacritty.toml" > "$ALACRITTY_DIR/.alacritty.toml.tmp" &&
                mv "$ALACRITTY_DIR/.alacritty.toml.tmp" "$ALACRITTY_DIR/alacritty.toml"
        fi
    fi
fi



# ══════════════════════════════════════════════════════════════════════════════
# GHOSTTY — update ~/.config/ghostty/config or config.ghostty
# ══════════════════════════════════════════════════════════════════════════════
GHOSTTY_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/config"
[[ ! -f "$GHOSTTY_CFG" && -f "${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/config.ghostty" ]] && GHOSTTY_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/config.ghostty"
# Ensure custom themes shipped with dwm are present
GHOSTTY_THEMES_SRC="$HOME/.local/share/dwm/ghostty/themes"
GHOSTTY_THEMES_DST="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/themes"
mkdir -p "$GHOSTTY_THEMES_DST"
if [[ -d "$GHOSTTY_THEMES_SRC" ]]; then
    cp -r "$GHOSTTY_THEMES_SRC/"* "$GHOSTTY_THEMES_DST/" 2>/dev/null || true
fi

# Generated theme from the active terminal palette — used whenever a theme
# section does not name a Ghostty theme (e.g. [theme.dynamic]) or selects
# ghostty_theme = "custom".
cat > "$GHOSTTY_THEMES_DST/dwm-dynamic" <<EOF
background = $TERM_BG
foreground = $TERM_FG

palette = 0=$TERM_C0
palette = 1=$TERM_C1
palette = 2=$TERM_C2
palette = 3=$TERM_C3
palette = 4=$TERM_C4
palette = 5=$TERM_C5
palette = 6=$TERM_C6
palette = 7=$TERM_C7
palette = 8=$TERM_C8
palette = 9=$TERM_C9
palette = 10=$TERM_C10
palette = 11=$TERM_C11
palette = 12=$TERM_C12
palette = 13=$TERM_C13
palette = 14=$TERM_C14
palette = 15=$TERM_C15

cursor-color = $TERM_CURSOR
selection-background = $TERM_CURSOR
selection-foreground = $TERM_BG
EOF

# ghostty_theme = "custom" (or unset) falls back to the generated palette theme
if [[ -n "$GHOSTTY_THEME" && "$GHOSTTY_THEME" != "custom" ]]; then
    GHOSTTY_TARGET="$GHOSTTY_THEME"
else
    GHOSTTY_TARGET="dwm-dynamic"
fi
if [[ -f "$GHOSTTY_CFG" ]]; then
    if grep -q "^theme[[:space:]]*=" "$GHOSTTY_CFG"; then
        sed -i "s|^theme[[:space:]]*=.*|theme = $GHOSTTY_TARGET|" "$GHOSTTY_CFG"
    else
        echo "theme = $GHOSTTY_TARGET" >> "$GHOSTTY_CFG"
    fi
    # Remove any manually set background/foreground so the named theme controls colors
    sed -i '/^background[[:space:]]*=[^=]/d' "$GHOSTTY_CFG"
    sed -i '/^foreground[[:space:]]*=[^=]/d' "$GHOSTTY_CFG"
fi


# ══════════════════════════════════════════════════════════════════════════════
# ROFI — update @theme line in ~/.config/rofi/config.rasi
# ══════════════════════════════════════════════════════════════════════════════
ROFI_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/rofi/config.rasi"
ROFI_THEMES_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/rofi/themes"
ROFI_TARGET=""
if [[ -n "$ROFI_THEME" ]]; then
    ROFI_TARGET="$ROFI_THEME"
else
    # Generated rofi palette — same variable names and structure as
    # roundednord.rasi — used whenever a theme section does not name a rofi
    # theme (e.g. [theme.dynamic]).
    mkdir -p "$ROFI_THEMES_DIR"
    cat > "$ROFI_THEMES_DIR/dwm-dynamic.rasi" <<EOF
/* Auto-generated by theme-apply.sh — dynamic DWM & wallpaper palette */
* {
    bg0:    ${TERM_BG}F2;
    bg1:    ${SEL_BG};
    bg2:    ${TERM_C8}80;
    bg3:    ${TERM_CURSOR}F2;
    fg0:    ${TERM_FG};
    fg1:    ${SEL_FG};
    fg2:    ${TERM_FG};
    fg3:    ${TERM_C8};
}

@import "rounded-template.rasi"

element selected {
    text-color: @bg1;
}
EOF
    ROFI_TARGET="dwm-dynamic"
fi
if [[ -n "$ROFI_TARGET" && -f "$ROFI_CFG" ]]; then
    if grep -q '@theme' "$ROFI_CFG"; then
        sed -i "s|@theme \".*\"|@theme \"themes/$ROFI_TARGET.rasi\"|g" "$ROFI_CFG"
    else
        echo "@theme \"themes/$ROFI_TARGET.rasi\"" >> "$ROFI_CFG"
    fi
fi


# ══════════════════════════════════════════════════════════════════════════════
# GTK DARK / LIGHT MODE & DYNAMIC THEME COLORS
# ══════════════════════════════════════════════════════════════════════════════
if [[ "$DARK_MODE" == "true" ]]; then
    GTK_COLOR_SCHEME="prefer-dark"
    GTK_THEME_NAME="Adwaita-dark"
    GTK_DARK_PREF=1
else
    GTK_COLOR_SCHEME="default"
    GTK_THEME_NAME="Adwaita"
    GTK_DARK_PREF=0
fi

# Determine closest GNOME accent color name (blue, teal, green, yellow, orange, red, pink, purple, slate)
GNOME_ACCENT="$(python3 -c "
import colorsys, sys

def hex_to_rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i+2], 16) / 255.0 for i in (0, 2, 4))

gnome_accents = {
    'blue': '#3584e4',
    'teal': '#21a499',
    'green': '#3a944a',
    'yellow': '#e5a50a',
    'orange': '#e66100',
    'red': '#e01b24',
    'pink': '#d56199',
    'purple': '#9141ac',
}

def closest(color_hex):
    try:
        r, g, b = hex_to_rgb(color_hex)
        h, s, v = colorsys.rgb_to_hsv(r, g, b)
        if s < 0.15:
            return 'slate'
        best = 'blue'
        best_diff = 999.0
        for name, code in gnome_accents.items():
            r2, g2, b2 = hex_to_rgb(code)
            h2, s2, v2 = colorsys.rgb_to_hsv(r2, g2, b2)
            diff = min(abs(h - h2), 1.0 - abs(h - h2))
            if diff < best_diff:
                best_diff = diff
                best = name
        return best
    except Exception:
        return 'blue'

print(closest(sys.argv[1]))
" "$TERM_CURSOR" 2>/dev/null || echo "blue")"

# Helper: set or add a key in a [Settings] ini file without destroying other settings
gtk_ini_set() {
    local file="$1" key="$2" value="$3"
    mkdir -p "$(dirname "$file")"
    if [[ ! -f "$file" ]]; then
        printf '[Settings]\n%s=%s\n' "$key" "$value" > "$file"
        return
    fi
    if grep -q "^${key}" "$file"; then
        sed -i "s|^${key}=.*|${key}=${value}|" "$file"
    elif grep -q '^\[Settings\]' "$file"; then
        sed -i "/^\[Settings\]/a ${key}=${value}" "$file"
    else
        printf '\n[Settings]\n%s=%s\n' "$key" "$value" >> "$file"
    fi
}

# GTK3 Settings
gtk_ini_set "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini" \
    "gtk-application-prefer-dark-theme" "$GTK_DARK_PREF"
gtk_ini_set "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini" \
    "gtk-theme-name" "$GTK_THEME_NAME"

# GTK4 Settings
gtk_ini_set "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-4.0/settings.ini" \
    "gtk-application-prefer-dark-theme" "$GTK_DARK_PREF"
gtk_ini_set "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-4.0/settings.ini" \
    "gtk-theme-name" "$GTK_THEME_NAME"

# GTK2 Settings
printf 'gtk-theme-name="%s"\n' "$GTK_THEME_NAME" > "$HOME/.gtkrc-2.0"

# ── Dynamic GTK 3 Colors (~/.config/gtk-3.0/src/_colors.css) ─────────────────
GTK3_COLORS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/src/_colors.css"
if [[ -d "$(dirname "$GTK3_COLORS_FILE")" ]]; then
    cat > "$GTK3_COLORS_FILE" <<EOF
/* Auto-generated by theme-apply.sh — dynamic DWM & wallpaper palette */
@define-color theme_fg_color $NORM_FG;
@define-color theme_text_color @theme_fg_color;
@define-color theme_bg_color $NORM_BG;
@define-color theme_base_color $TERM_BG;
@define-color theme_selected_bg_color $TERM_CURSOR;
@define-color theme_selected_fg_color $SEL_FG;

@define-color insensitive_bg_color $NORM_BG;
@define-color insensitive_fg_color $TERM_C8;
@define-color insensitive_base_color $TERM_BG;

@define-color theme_unfocused_fg_color $TERM_C8;
@define-color theme_unfocused_text_color @theme_fg_color;
@define-color theme_unfocused_bg_color $TERM_BG;
@define-color theme_unfocused_base_color $TERM_BG;
@define-color theme_unfocused_selected_bg_color $TERM_C8;
@define-color theme_unfocused_selected_fg_color @theme_fg_color;

@define-color borders $NORM_BORDER;
@define-color unfocused_borders $TERM_C8;

@define-color warning_color $TERM_C3;
@define-color error_color $TERM_C1;
@define-color success_color $TERM_C2;

@define-color fg_color @theme_fg_color;
@define-color text_color @theme_fg_color;
@define-color bg_color $NORM_BG;
@define-color base_color $TERM_BG;
@define-color selected_bg_color @theme_selected_bg_color;
@define-color selected_fg_color @theme_selected_fg_color;

@define-color unfocused_fg_color @theme_unfocused_fg_color;
@define-color unfocused_text_color @theme_fg_color;
@define-color unfocused_bg_color @theme_unfocused_bg_color;
@define-color unfocused_base_color @theme_unfocused_base_color;
@define-color unfocused_selected_bg_color @theme_unfocused_selected_bg_color;
@define-color unfocused_selected_fg_color @theme_fg_color;

@define-color wm_title @theme_fg_color;
@define-color wm_unfocused_title $TERM_C8;
@define-color wm_highlight rgba(0, 0, 0, 0);
@define-color wm_borders_edge rgba(255, 255, 255, 0.05);
@define-color wm_bg_a $NORM_BG;
@define-color wm_bg_b $TERM_BG;
@define-color wm_shadow alpha(black, 0.5);
@define-color wm_border $NORM_BORDER;
@define-color wm_button_hover_color_a $NORM_BORDER;
@define-color wm_button_hover_color_b $SEL_BG;
@define-color wm_button_active_color_a $TERM_CURSOR;
@define-color wm_button_active_color_b $TERM_CURSOR;
@define-color wm_button_active_color_c $TERM_CURSOR;

@define-color content_view_bg $TERM_BG;
@define-color text_view_bg $TERM_BG;
@define-color budgie_tasklist_indicator_color $TERM_CURSOR;
@define-color budgie_tasklist_indicator_color_active $TERM_CURSOR;
@define-color placeholder_text_color $TERM_C8;
EOF
fi

# ── Dynamic GTK 4 / Libadwaita Colors (~/.config/gtk-4.0/gtk.css) ───────────
GTK4_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-4.0"
mkdir -p "$GTK4_DIR"
rm -f "$GTK4_DIR/gtk.css" "$GTK4_DIR/gtk-dark.css"

cat > "$GTK4_DIR/gtk.css" <<EOF
/* Auto-generated by theme-apply.sh — dynamic DWM & wallpaper palette */
@import url("/usr/share/themes/Nordic-darker/gtk-4.0/gtk.css");

@define-color accent_color $TERM_CURSOR;
@define-color accent_bg_color $TERM_CURSOR;
@define-color accent_fg_color $SEL_FG;
@define-color window_bg_color $TERM_BG;
@define-color window_fg_color $NORM_FG;
@define-color view_bg_color $TERM_BG;
@define-color view_fg_color $NORM_FG;
@define-color headerbar_bg_color $NORM_BG;
@define-color headerbar_fg_color $NORM_FG;
@define-color headerbar_border_color $NORM_BORDER;
@define-color card_bg_color $NORM_BG;
@define-color card_fg_color $NORM_FG;
@define-color dialog_bg_color $NORM_BG;
@define-color dialog_fg_color $NORM_FG;
@define-color popover_bg_color $NORM_BG;
@define-color popover_fg_color $NORM_FG;

@define-color theme_bg_color $NORM_BG;
@define-color theme_fg_color $NORM_FG;
@define-color theme_base_color $TERM_BG;
@define-color theme_text_color $NORM_FG;
@define-color theme_selected_bg_color $TERM_CURSOR;
@define-color theme_selected_fg_color $SEL_FG;
@define-color borders $NORM_BORDER;
EOF

# Symlink gtk-dark.css to gtk.css so both modes stay synchronized
ln -sf "gtk.css" "$GTK4_DIR/gtk-dark.css"

# Live D-Bus update — affects running GTK4 apps, Flatpaks, and XDG portals
if command -v gsettings &>/dev/null; then
    gsettings set org.gnome.desktop.interface color-scheme "$GTK_COLOR_SCHEME" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface gtk-theme    "$GTK_THEME_NAME"   2>/dev/null || true
    if [[ -n "$GNOME_ACCENT" ]]; then
        gsettings set org.gnome.desktop.interface accent-color "$GNOME_ACCENT" 2>/dev/null || true
    fi
fi

# ── Shared GTK setting reads (icon + cursor + font rasterization) ──────────────
GTK3_INI="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini"
ini_setting() {
    awk -v key="$1" '
        /^[[:space:]]*\[/ { in_settings = ($0 ~ /^\[Settings\]/); next }
        in_settings && $0 ~ "^[[:space:]]*" key "[[:space:]]*=" {
            sub(/^[^=]*=[[:space:]]*/, "")
            gsub(/^[[:space:]]+|[[:space:]]+$/, "")
            print; exit
        }
    ' "$2" 2>/dev/null
}
ICON_THEME="$(ini_setting gtk-icon-theme-name "$GTK3_INI")"
[[ -n "$ICON_THEME" ]] || ICON_THEME="hicolor"
CURSOR_THEME="$(ini_setting gtk-cursor-theme-name "$GTK3_INI")"
# dwm-session-launch validates this value against [A-Za-z0-9._+@-]
case "$CURSOR_THEME" in "" | *" "* | *[!A-Za-z0-9._+@-]* | "." | "..") CURSOR_THEME="default" ;; esac
CURSOR_SIZE="$(ini_setting gtk-cursor-theme-size "$GTK3_INI")"
[[ "$CURSOR_SIZE" =~ ^[0-9]{1,3}$ ]] || CURSOR_SIZE=24

# ── Managed XSETTINGS config — consumed by dwm-xsettings / xsettingsd ─────────
# Keeps running GTK2/GTK3/Chromium windows on the active theme, cursor and font
# settings without relaunching. The header line is a dwm-xsettings contract.
XSETTINGS_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/dwm/xsettingsd.conf"
PRESERVED_DPI="$(grep -m1 '^Xft/DPI ' "$XSETTINGS_CONF" 2>/dev/null || true)"
XFT_AA="$(ini_setting gtk-xft-antialias "$GTK3_INI")"; [[ "$XFT_AA" =~ ^[01]$ ]] || XFT_AA=1
XFT_HINT="$(ini_setting gtk-xft-hinting "$GTK3_INI")"; [[ "$XFT_HINT" =~ ^[01]$ ]] || XFT_HINT=1
XFT_HINTSTYLE="$(ini_setting gtk-xft-hintstyle "$GTK3_INI")"
case "$XFT_HINTSTYLE" in hintnone | hintslight | hintmedium | hintfull) ;; *) XFT_HINTSTYLE="hintslight" ;; esac
XFT_RGBA="$(ini_setting gtk-xft-rgba "$GTK3_INI")"
case "$XFT_RGBA" in none | rgb | bgr | vrgb | vbgr) ;; *) XFT_RGBA="rgb" ;; esac
mkdir -p "$(dirname "$XSETTINGS_CONF")"
cat > "$XSETTINGS_CONF" <<EOF
# Auto-generated by theme-apply.sh - do not edit manually.
Net/ThemeName "$GTK_THEME_NAME"
Net/IconThemeName "$ICON_THEME"
Gtk/CursorThemeName "$CURSOR_THEME"
Gtk/CursorThemeSize $CURSOR_SIZE
Net/EnableEventSounds 1
EnableInputFeedbackSounds 0
Xft/Antialias $XFT_AA
Xft/Hinting $XFT_HINT
Xft/HintStyle "$XFT_HINTSTYLE"
Xft/RGBA "$XFT_RGBA"
EOF
[[ -n "$PRESERVED_DPI" ]] && printf '%s\n' "$PRESERVED_DPI" >> "$XSETTINGS_CONF"

# Live XSETTINGS convergence: start the session daemon or HUP-reload it so
# already-running windows follow the new theme. Skipped inside appearance
# transactions (dwm's async theme-apply run converges the daemon there).
if [[ "${DWM_APPEARANCE_TRANSACTIONAL:-0}" != "1" &&
      "${DWM_APPEARANCE_LIVE_ONLY:-0}" != "1" &&
      "${DWM_APPEARANCE_RUNTIME_ONLY:-0}" != "1" ]] &&
   command -v xsettingsd &>/dev/null; then
    APPLY_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    XSETTINGS_HELPER=""
    [[ -x "$APPLY_DIR/dwm-xsettings" ]] && XSETTINGS_HELPER="$APPLY_DIR/dwm-xsettings"
    [[ -z "$XSETTINGS_HELPER" ]] && XSETTINGS_HELPER="$(command -v dwm-xsettings 2>/dev/null || true)"
    if [[ -n "$XSETTINGS_HELPER" ]]; then
        "$XSETTINGS_HELPER" session-apply >/dev/null 2>&1 || true
    fi
fi


# ══════════════════════════════════════════════════════════════════════════════
# QT DARK / LIGHT + DYNAMIC PALETTE (qt6ct / qt5ct)
# ══════════════════════════════════════════════════════════════════════════════
# Prefer qt6ct > qt5ct; fall back to gtk3 (inherits GTK theme set above)
if command -v qt6ct &>/dev/null; then
    QT_PLATFORM_THEME="qt6ct"
elif command -v qt5ct &>/dev/null; then
    QT_PLATFORM_THEME="qt5ct"
else
    QT_PLATFORM_THEME="gtk3"
fi

# Check if QT theme, dark mode, or palette actually changed
THEME_ENV_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/dwm/theme-env.sh"
MODE_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/dwm/appearance"
MODE_STATE_FILE="$MODE_STATE_DIR/theme-mode.state"
PREV_QT_THEME=""
PREV_DARK_MODE=""
if [[ -f "$THEME_ENV_FILE" ]]; then
    PREV_QT_THEME="$(grep '^export QT_QPA_PLATFORMTHEME=' "$THEME_ENV_FILE" 2>/dev/null | cut -d'=' -f2- || true)"
fi
[[ -f "$MODE_STATE_FILE" ]] && PREV_DARK_MODE="$(cat "$MODE_STATE_FILE" 2>/dev/null || true)"

# ── Dynamic Qt palette (dwm-dynamic.conf) ─────────────────────────────────────
# Each color group lists 20 QPalette roles in Qt's ColorRole enum order:
# WindowText, Button, Light, Midlight, Dark, Mid, Text, BrightText, ButtonText,
# Base, Window, Shadow, Highlight, HighlightedText, Link, LinkVisited,
# AlternateBase, NoRole, ToolTipBase, ToolTipText.
QT_SCHEME_CHANGED=0
QT_ACTIVE_LIST="$TERM_FG, $NORM_BG, $TERM_C8, $TERM_C8, $TERM_BG, $TERM_C0, $TERM_FG, $TERM_FG, $TERM_FG, $TERM_BG, $TERM_BG, $TERM_C8, $TERM_CURSOR, $SEL_FG, $TERM_CURSOR, $TERM_C5, $TERM_C0, #000000, $NORM_BG, $TERM_FG"
QT_DISABLED_LIST="$TERM_C8, $TERM_BG, $TERM_C8, $TERM_C8, $TERM_BG, $TERM_C0, $TERM_C8, $TERM_C8, $TERM_C8, $TERM_BG, $TERM_BG, $TERM_C0, $TERM_C0, $TERM_C8, $TERM_C8, $TERM_C8, $TERM_BG, #000000, $TERM_BG, $TERM_C8"

qt_ini_set() {
    local file="$1" key="$2" value="$3"
    if grep -q "^${key}=" "$file"; then
        sed -i "s|^${key}=.*|${key}=${value}|" "$file"
    elif grep -q '^\[Appearance\]' "$file"; then
        sed -i "/^\[Appearance\]/a ${key}=${value}" "$file"
    else
        printf '\n[Appearance]\n%s=%s\n' "$key" "$value" >> "$file"
    fi
}

qt_font_set_if_empty() {
    local file="$1" key="$2" value="$3"
    if grep -qE "^${key}=\"?," "$file"; then
        sed -i "s|^${key}=.*|${key}=\"${value}\"|" "$file"
    elif ! grep -q "^${key}=" "$file"; then
        if grep -q '^\[Fonts\]' "$file"; then
            sed -i "/^\[Fonts\]/a ${key}=\"${value}\"" "$file"
        else
            printf '\n[Fonts]\n%s="%s"\n' "$key" "$value" >> "$file"
        fi
    fi
}

for QT_TOOL in qt6ct qt5ct; do
    command -v "$QT_TOOL" &>/dev/null || continue
    QT_COLORS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/$QT_TOOL/colors"
    QT_DYNAMIC_SCHEME="$QT_COLORS_DIR/dwm-dynamic.conf"
    QT_SCHEME_OLD_HASH=""
    if [[ "$QT_TOOL" == "$QT_PLATFORM_THEME" && -f "$QT_DYNAMIC_SCHEME" ]]; then
        QT_SCHEME_OLD_HASH="$(sha256sum "$QT_DYNAMIC_SCHEME" | awk '{print $1}')"
    fi
    mkdir -p "$QT_COLORS_DIR"
    cat > "$QT_DYNAMIC_SCHEME" <<EOF
# Auto-generated by theme-apply.sh — dynamic DWM & wallpaper palette.
[ColorScheme]
active_colors=$QT_ACTIVE_LIST
disabled_colors=$QT_DISABLED_LIST
inactive_colors=$QT_ACTIVE_LIST
EOF
    if [[ "$QT_TOOL" == "$QT_PLATFORM_THEME" ]]; then
        [[ "$QT_SCHEME_OLD_HASH" != "$(sha256sum "$QT_DYNAMIC_SCHEME" | awk '{print $1}')" ]] && QT_SCHEME_CHANGED=1
    fi
    QT_CT_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/$QT_TOOL/$QT_TOOL.conf"
    if [[ -f "$QT_CT_CONF" ]]; then
        qt_ini_set "$QT_CT_CONF" "custom_palette" "true"
        qt_ini_set "$QT_CT_CONF" "color_scheme_path" "$QT_DYNAMIC_SCHEME"
        if [[ "$QT_TOOL" == "qt6ct" ]]; then
            qt_font_set_if_empty "$QT_CT_CONF" "general" "IosevkaTerm Nerd Font Propo,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
            qt_font_set_if_empty "$QT_CT_CONF" "fixed" "IosevkaTerm Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
        else
            qt_font_set_if_empty "$QT_CT_CONF" "general" "IosevkaTerm Nerd Font Propo,11,-1,5,50,0,0,0,0,0"
            qt_font_set_if_empty "$QT_CT_CONF" "fixed" "IosevkaTerm Nerd Font,11,-1,5,50,0,0,0,0,0"
        fi
    fi
done

# Write persistent env file — consumed by autostart.sh, dwm-session-launch and
# the appearance helpers, which accept exactly the three exports below.
mkdir -p "$(dirname "$THEME_ENV_FILE")"
cat > "$THEME_ENV_FILE" <<EOF
# Auto-generated by theme-apply.sh — do not edit manually.
export QT_QPA_PLATFORMTHEME=$QT_PLATFORM_THEME
export XCURSOR_THEME=$CURSOR_THEME
export XCURSOR_SIZE=$CURSOR_SIZE
EOF
mkdir -p "$MODE_STATE_DIR"
printf '%s\n' "$DARK_MODE" > "$MODE_STATE_FILE"

# Propagate to D-Bus-activated services already running in this session
if command -v dbus-update-activation-environment &>/dev/null; then
    dbus-update-activation-environment QT_QPA_PLATFORMTHEME="$QT_PLATFORM_THEME" \
        XCURSOR_THEME="$CURSOR_THEME" XCURSOR_SIZE="$CURSOR_SIZE" 2>/dev/null || true
fi

# Restart flameshot only if it is already running AND the theme/mode actually changed
if pgrep -x flameshot &>/dev/null; then
    if [[ -n "$PREV_QT_THEME" && ("$QT_PLATFORM_THEME" != "$PREV_QT_THEME" || "$DARK_MODE" != "$PREV_DARK_MODE" || "$QT_SCHEME_CHANGED" == 1) ]]; then
        pkill -x flameshot 2>/dev/null || true
        for _ in {1..20}; do
            pgrep -x flameshot &>/dev/null || break
            sleep 0.1
        done
        # 200>&- keeps flameshot from inheriting the flock descriptor — an
        # inherited lock would block every future theme-apply run.
        QT_QPA_PLATFORMTHEME="$QT_PLATFORM_THEME" flameshot 200>&- >/dev/null 2>&1 &
        disown 2>/dev/null || true
    fi
fi


echo "theme-apply: applied theme '$THEME_NAME'"
