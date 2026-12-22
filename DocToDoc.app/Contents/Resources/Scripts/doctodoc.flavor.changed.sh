#!/bin/bash
# doctodoc.flavor.changed.sh - Remember the flavor picked for the current output
# format, so picking that format again selects it (see initial_flavor).

source "${OMC_APP_BUNDLE_PATH}/Contents/Resources/Scripts/lib.doctodoc.sh"

main_format="$OMC_ACTIONUI_VIEW_13_VALUE"
flavor="$OMC_ACTIONUI_VIEW_17_VALUE"

if flavor_belongs_to_format "$main_format" "$flavor"; then
    "$defaults_tool" write "$DEFAULTS_DOMAIN" "$(flavor_setting_key "$main_format")" "$flavor"
    status=$?
    if [ "$status" -ne 0 ]; then
        printf 'DocToDoc: could not save the %s flavor %s (defaults exit status %s)\n' \
            "$main_format" "$flavor" "$status" >&2
    fi
fi
