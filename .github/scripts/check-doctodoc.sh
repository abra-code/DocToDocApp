#!/bin/bash
# Checks DocToDoc itself, installed by install-applet.sh: its pandoc runs on this system, and it is
# offered for the document types it declares.
#
# Usage: check-doctodoc.sh
# Environment: PANDOC_VERSION.

app="$HOME/Applications/DocToDoc.app"

# The bundled pandoc, which every conversion runs
pandoc_version="$("$app/Contents/Helpers/pandoc" --version | /usr/bin/head -n 1)"
if [ "$pandoc_version" != "pandoc $PANDOC_VERSION" ]; then
    echo "::error::DocToDoc's pandoc reports '$pandoc_version', expected 'pandoc $PANDOC_VERSION'"
    exit 1
fi

# The file managers' services list has the types only DocToDoc's own declarations give (an ODT and a
# reStructuredText document): the engine's command-services.py reads them
services="$HOME/.local/share/command/services/com.abracode.doctodoc.services"
if [ ! -f "$services" ]; then
    echo "::error::no services list at $services"
    exit 1
fi
for mime_type in application/vnd.oasis.opendocument.text text/x-rst; do
    listed="$(/usr/bin/grep -c "^MimeTypes=.*[=;]$mime_type;" "$services")"
    if [ "$listed" != "1" ]; then
        echo "::error::the services list does not take $mime_type:"
        /usr/bin/cat "$services"
        exit 1
    fi
done
echo "DocToDoc checked, with $pandoc_version"
