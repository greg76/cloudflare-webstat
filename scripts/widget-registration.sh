#!/bin/sh
set -eu

if [ "$#" -ne 0 ]; then
    echo "Usage: $0" >&2
    exit 1
fi

widget_id=com.greg.webstat.widget
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
extension_suffix=/Contents/PlugIns/WebStatsWidget.appex

# Query separately so a registry connection failure cannot look like no matches.
listing=$(/usr/bin/pluginkit -m -A -D -v -i "$widget_id")
paths=$(printf '%s\n' "$listing" | awk -F '\t' -v id="$widget_id" '
    {
        entry = $1
        sub(/^[[:space:]+=!?-]+/, "", entry)
        if (index(entry, id "(") == 1) {
            if (NF != 4 || substr($4, 1, 1) != "/") {
                print "Unexpected PlugInKit listing format." > "/dev/stderr"
                exit 1
            }
            if (!seen[$4]++) print $4
        }
    }
')

if [ -z "$paths" ]; then
    echo "No registered widgets found for $widget_id."
    exit 0
fi

# Validate every path before changing any registrations.
while IFS= read -r extension; do
    case "$extension" in
        /*.app"$extension_suffix") ;;
        *)
            echo "Unexpected widget bundle path: $extension" >&2
            exit 1
            ;;
    esac
done <<EOF
$paths
EOF

while IFS= read -r extension; do
    app=${extension%"$extension_suffix"}
    echo "Unregistering widget: $extension"
    /usr/bin/pluginkit -r "$extension"
    echo "Unregistering app: $app"
    "$lsregister" -u "$app"
done <<EOF
$paths
EOF
