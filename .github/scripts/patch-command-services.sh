#!/bin/bash
# Replaces the installed AppletBuilder's command-services.py with the fixed one of this repository, for
# Command Workshop 6.0.1 only.
#
# 6.0.1's script takes a service's file types only from a fixed table, so on Linux "Convert with
# DocToDoc" would show only for Markdown, HTML and RTF. The fix (OMC commit 6b48953: MIME types from the
# applet's own UTImportedTypeDeclarations) comes after 6.0.1; until DocToDoc is built with a release that
# has it, the build takes that script from Distribution/command-workshop-6.0.1-fixes. The build copies
# AppletBuilder's Command.framework into DocToDoc, so the script goes into AppletBuilder's. With another
# COMMAND_WORKSHOP_VERSION this fails, so that the step, this script and the fixes folder are removed
# rather than left to replace a newer script.
#
# Usage: patch-command-services.sh <DocToDoc checkout>
# Environment: COMMAND_WORKSHOP_VERSION.

if [ "$COMMAND_WORKSHOP_VERSION" != "6.0.1" ]; then
    echo "::error::Command Workshop $COMMAND_WORKSHOP_VERSION: remove this step, its script and Distribution/command-workshop-6.0.1-fixes if the release has OMC commit 6b48953"
    exit 1
fi
script=/home/builder/Applications/AppletBuilder.app/Contents/Frameworks/Command.framework/Support/command-services.py
if [ ! -f "$script" ]; then
    echo "::error::no $script"
    exit 1
fi
/bin/cp "$1/Distribution/command-workshop-6.0.1-fixes/command-services.py" "$script" || exit 1
/bin/chmod 755 "$script" || exit 1
/bin/chown builder: "$script" || exit 1
echo "Replaced $script"
