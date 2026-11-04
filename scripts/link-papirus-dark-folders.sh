#!/usr/bin/env bash
set -e

THEME_DIR="$HOME/.local/share/icons/Papirus-Dark"
SRC_THEME="/usr/share/icons/Papirus"
COLOR="${1:-black}"

echo "Configuring Papirus-Dark folder icons to color: $COLOR"

sizes=(16x16 22x22 24x24 32x32 48x48 64x64)

for size in "${sizes[@]}"; do
    dest_dir="$THEME_DIR/$size/places"
    src_dir="$SRC_THEME/$size/places"
    mkdir -p "$dest_dir"

    # Find all folder-* and user-* symlinks in the source Papirus theme
    # that point to default blue folders, e.g. folder.svg -> folder-blue.svg
    # or folder-documents.svg -> folder-blue-documents.svg
    for link in "$src_dir"/{folder,user}-*.svg "$src_dir"/folder.svg "$src_dir"/user-home.svg "$src_dir"/user-desktop.svg; do
        [ -e "$link" ] || [ -L "$link" ] || continue
        base_name="$(basename "$link")"

        # Check what the original symlink points to
        if [ -L "$link" ]; then
            target="$(readlink "$link")"
            # If target has -blue-, replace it with -$COLOR-
            # Or if target is folder-blue.svg, replace with folder-$COLOR.svg
            new_target="${target//-blue/-$COLOR}"
            # Check if this new target exists in src_dir
            if [ -f "$src_dir/$new_target" ]; then
                ln -sf "$src_dir/$new_target" "$dest_dir/$base_name"
            fi
        fi
    done
done

# Also ensure 16x16 symbolic places if any
if [ -d "$SRC_THEME/16x16/places" ]; then
    mkdir -p "$THEME_DIR/16x16/places"
    for link in "$SRC_THEME/16x16/places"/{folder,user}*.svg; do
        [ -L "$link" ] || continue
        base_name="$(basename "$link")"
        target="$(readlink "$link")"
        new_target="${target//-blue/-$COLOR}"
        if [ -f "$SRC_THEME/16x16/places/$new_target" ]; then
            ln -sf "$SRC_THEME/16x16/places/$new_target" "$THEME_DIR/16x16/places/$base_name"
        fi
    done
fi

gtk-update-icon-cache -f -t "$THEME_DIR" 2>/dev/null || true
echo "Folder icons recolored to $COLOR successfully."
