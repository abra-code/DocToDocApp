#!/bin/bash
# doctodoc.reveal.in.finder.sh - Show the selected file in Finder (macOS) or the file manager (Linux)

# Get selected file path from table (column 2)
selected_path="$OMC_ACTIONUI_TABLE_10_COLUMN_2_VALUE"

if [ -n "$selected_path" ] && [ -e "$selected_path" ]; then
    "$OMC_OMC_SUPPORT_PATH/open" -R "$selected_path"
else
    alert="$OMC_OMC_SUPPORT_PATH/alert"
    "$alert" --level caution --title "DocToDoc" "File does not exist"
fi
