#!/bin/sh
# Installs (or upgrades) the WebbScreen wallpaper plugin for the current user.
# SPDX-FileCopyrightText: 2026 postadelmaga
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PKG="$DIR/package"
ID="org.kde.webbscreen"
DOMAIN="plasma_wallpaper_$ID"
LOCALE_DST="${XDG_DATA_HOME:-$HOME/.local/share}/locale"

if ! command -v kpackagetool6 >/dev/null 2>&1; then
    echo "kpackagetool6 not found — install kf6-package / kpackage." >&2
    exit 1
fi

# Compile any .po translations if msgfmt is available, then install .mo files
# into the user's locale directory so KLocalizedString loads them for Plasma.
if command -v msgfmt >/dev/null 2>&1; then
    for po in "$DIR"/po/*.po; do
        [ -f "$po" ] || continue
        lang=$(basename "$po" .po)
        mkdir -p "$PKG/contents/locale/$lang/LC_MESSAGES"
        msgfmt --check -o "$PKG/contents/locale/$lang/LC_MESSAGES/$DOMAIN.mo" "$po"
    done
fi

for mo in "$PKG"/contents/locale/*/LC_MESSAGES/"$DOMAIN.mo"; do
    [ -f "$mo" ] || continue
    lang=$(basename "$(dirname "$(dirname "$mo")")")
    mkdir -p "$LOCALE_DST/$lang/LC_MESSAGES"
    cp -f "$mo" "$LOCALE_DST/$lang/LC_MESSAGES/$DOMAIN.mo"
done

if kpackagetool6 --type Plasma/Wallpaper --show "$ID" >/dev/null 2>&1; then
    echo "Upgrading $ID…"
    kpackagetool6 --type Plasma/Wallpaper --upgrade "$PKG"
else
    echo "Installing $ID…"
    kpackagetool6 --type Plasma/Wallpaper --install "$PKG"
fi

echo
echo "Done. Restart Plasma to pick up the changes:"
echo "    systemctl --user restart plasma-plasmashell.service"
echo
echo "Then: right click the desktop → Configure Desktop and Wallpaper →"
echo "      Wallpaper type: \"Webb Screen\"."
