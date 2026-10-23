#!/bin/sh
set -eu

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 APP_BUNDLE INSTALL_DIRECTORY" >&2
    exit 1
fi

source_app=$1
install_dir=$2
destination="$install_dir/WebStats.app"

if [ ! -d "$source_app/Contents" ]; then
    echo "App bundle not found: $source_app" >&2
    exit 1
fi

mkdir -p "$install_dir"
staging=$(mktemp -d "$install_dir/.WebStats-install.XXXXXX")
backup="$staging/previous.app"

# Keep the previous app available for recovery if replacement is interrupted.
cleanup() {
    if [ -e "$backup" ] || [ -L "$backup" ]; then
        echo "Previous installation retained at: $backup" >&2
    else
        rm -rf "$staging"
    fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

/usr/bin/ditto "$source_app" "$staging/WebStats.app"
/usr/bin/codesign --verify --deep --strict "$staging/WebStats.app"
if [ -e "$destination" ] || [ -L "$destination" ]; then
    mv "$destination" "$backup"
fi
if ! mv "$staging/WebStats.app" "$destination"; then
    if [ -e "$backup" ] || [ -L "$backup" ]; then
        mv "$backup" "$destination"
    fi
    exit 1
fi
rm -rf "$backup"
echo "Installed: $destination"
