#!/bin/sh
# Extracts translatable strings into the .pot template, updates .po catalogs
# and compiles .mo catalogs into package/contents/locale/.
# SPDX-FileCopyrightText: 2026 postadelmaga
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$DIR/.." && pwd)
DOMAIN="plasma_wallpaper_org.kde.webbscreen"
POT="$DIR/$DOMAIN.pot"

if command -v xgettext >/dev/null 2>&1; then
    (cd "$ROOT" && xgettext \
        --from-code=UTF-8 \
        --language=JavaScript \
        --kde \
        -ki18nd:2 \
        -ki18ndc:2c,3 \
        -ki18ndp:2,3 \
        -ki18ndcp:2c,3,4 \
        --package-name="Webb Screen" \
        --copyright-holder="postadelmaga" \
        --output="$POT" \
        package/contents/ui/*.qml)
fi

for po in "$DIR"/*.po; do
    [ -f "$po" ] || continue
    lang=$(basename "$po" .po)
    if command -v msgmerge >/dev/null 2>&1 && [ -f "$POT" ]; then
        msgmerge --quiet --update --backup=none "$po" "$POT"
    fi
    if command -v msgfmt >/dev/null 2>&1; then
        out_dir="$ROOT/package/contents/locale/$lang/LC_MESSAGES"
        mkdir -p "$out_dir"
        msgfmt --check -o "$out_dir/$DOMAIN.mo" "$po"
    fi
done
