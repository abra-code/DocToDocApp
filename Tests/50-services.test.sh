#!/bin/sh
# Tests/50-services.test.sh - the "Convert with DocToDoc" file service.
#
# The service is Info.plist only: Finder (Services) and the Linux file managers
# (the Command Engine plug-in) hand the selected documents to the main command,
# which opens a window with them in the list, the same way as documents dropped
# on the app icon (10-window covers that path). What can drift is the list of
# types: NSSendFileTypes names type identifiers, and a format that macOS does
# not know (reStructuredText, Org, ...) needs its own declaration in
# UTImportedTypeDeclarations, with the extensions that give a file the type and
# the MIME type the Linux file managers match. These checks keep the service,
# the declarations and the formats DocToDoc reads in step.
. "${OMCTEST_LIB:?set OMCTEST_LIB, or run via: appletbuilder test}"
. "$OMCTEST_TESTS/lib.test.doctodoc.sh"

section "preconditions"
check_preconditions

plister="$OMC_OMC_SUPPORT_PATH/plister"
info="$OMC_APP_BUNDLE_PATH/Contents/Info.plist"
commands="$OMC_APP_BUNDLE_PATH/Contents/Resources/Command.json"
service="/NSServices/0"

# The type identifiers macOS and Command Workshop on Linux both know, which
# need no declaration of DocToDoc's own
KNOWN_TYPES="net.daringfireball.markdown public.html public.rtf"
# Their extensions
KNOWN_TYPE_EXTENSIONS="md markdown html htm rtf"
# Inputs the service leaves out on purpose: plain text and data formats, and
# man pages (.1 to .9), are too general; the item would be on every such file
NOT_A_SERVICE_EXTENSIONS="txt json xml csv tsv 1 2 3 4 5 6 7 8 9"

plist_value() { # <pseudopath> -> the value, empty when there is none
    "$plister" get value "$info" "$1" 2>/dev/null
}

plist_count() { # <pseudopath> -> the item count, 0 when there is none
    local count
    count="$("$plister" get count "$info" "$1" 2>/dev/null)"
    printf '%s' "${count:-0}"
}

plist_strings() { # <pseudopath of an array of strings> -> one per line
    local count="$(plist_count "$1")"
    local index=0
    while [ "$index" -lt "$count" ]; do
        plist_value "$1/$index"
        printf '\n'
        index=$((index + 1))
    done
}

# --------------------------------------------------------------------------
section "the service runs the main command"
# --------------------------------------------------------------------------
check "one service" "1" "$(plist_count /NSServices)"
check "its menu item" "Convert with DocToDoc" "$(plist_value "$service/NSMenuItem/default")"
check "it runs the main command" "DocToDoc" "$(plist_value "$service/NSUserData")"
check "the main command is the first in Command.json" "0" \
    "$("$plister" find string DocToDoc "$commands" /COMMAND_LIST /NAME 2>/dev/null)"
check "the engine's message" "runOMCService" "$(plist_value "$service/NSMessage")"
check "the engine's port" "OMCService" "$(plist_value "$service/NSPortName")"
# Without NSRequiredContext, Finder shows the service only after the user turns
# it on in Keyboard settings
check "it is on without a trip to Settings" "dict" \
    "$("$plister" get type "$info" "$service/NSRequiredContext" 2>/dev/null)"
check "it takes files, not text" "0" "$(plist_count "$service/NSSendTypes")"

# --------------------------------------------------------------------------
section "every type the service takes is known or declared, with a MIME type"
# --------------------------------------------------------------------------
send_types="$(plist_strings "$service/NSSendFileTypes")"
send_type_count="$(printf '%s\n' "$send_types" | /usr/bin/wc -w)"
check "the service names types" "yes" "$([ "$send_type_count" -gt 20 ] && echo yes || echo no)"

undeclared=""
for identifier in $send_types; do
    if [ "$(contains " $KNOWN_TYPES " " $identifier ")" = "yes" ]; then
        continue
    fi
    index="$("$plister" find string "$identifier" "$info" /UTImportedTypeDeclarations /UTTypeIdentifier 2>/dev/null)"
    if [ -z "$index" ]; then
        undeclared="$undeclared $identifier"
        continue
    fi
    mime_type="$(plist_value "/UTImportedTypeDeclarations/$index/UTTypeTagSpecification/public.mime-type/0")"
    case "$mime_type" in
        */*) ;;
        *) undeclared="$undeclared $identifier(no-MIME-type)" ;;
    esac
done
check "no type is undeclared or without a MIME type" "" "$undeclared"

# --------------------------------------------------------------------------
section "every declared type is one DocToDoc reads, and the service takes it"
# --------------------------------------------------------------------------
extensions="$(doctodoc_call get_supported_extension_list)"
declaration_count="$(plist_count /UTImportedTypeDeclarations)"
check "types are declared" "yes" "$([ "$declaration_count" -gt 10 ] && echo yes || echo no)"

unread=""
untaken=""
declared_extensions=""
index=0
while [ "$index" -lt "$declaration_count" ]; do
    identifier="$(plist_value "/UTImportedTypeDeclarations/$index/UTTypeIdentifier")"
    if [ "$(contains " $(printf '%s\n' "$send_types" | /usr/bin/tr '\n' ' ') " " $identifier ")" = "no" ]; then
        untaken="$untaken $identifier"
    fi
    type_extensions="$(plist_strings "/UTImportedTypeDeclarations/$index/UTTypeTagSpecification/public.filename-extension")"
    if [ -z "$type_extensions" ]; then
        unread="$unread $identifier(no-extension)"
    fi
    declared_extensions="$declared_extensions $(printf '%s\n' "$type_extensions" | /usr/bin/tr '\n' ' ')"
    for extension in $type_extensions; do
        if [ "$(contains " $extensions " " $extension ")" = "no" ]; then
            unread="$unread .$extension"
        fi
    done
    index=$((index + 1))
done
check "every declared extension is a supported input" "" "$unread"
check "the service takes every declared type" "" "$untaken"

# --------------------------------------------------------------------------
section "every input DocToDoc reads is taken by the service, or left out on purpose"
# --------------------------------------------------------------------------
# A format a later pandoc adds shows up here until it is declared or excluded
not_taken=""
for extension in $extensions; do
    if [ "$(contains " $KNOWN_TYPE_EXTENSIONS $declared_extensions $NOT_A_SERVICE_EXTENSIONS " " $extension ")" = "no" ]; then
        not_taken="$not_taken .$extension"
    fi
done
check "no supported input is missing from the service" "" "$not_taken"

omctest_end
