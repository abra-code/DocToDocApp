# DocToDoc.app

![DocToDoc Icon](Icon/DocToDoc-Default-256x256@1x.png)

A native macOS and Linux applet for batch conversion of documents using [pandoc](https://pandoc.org) - a universal document converter.  
Bundles pandoc binary so no separate installation is required.

Built with **Command Workshop 6** engine - [github.com/abra-code/OMC](https://github.com/abra-code/OMC/)  
UI rendered by **ActionUI** - [github.com/abra-code/ActionUI](https://github.com/abra-code/ActionUI/)

## Features

- **Batch conversion** of multiple documents in one go
- **Drag & drop** files or folders onto the app to populate the file list
- **Convert with DocToDoc** in the Finder's Services menu, and in the Services submenu of GNOME Files, Dolphin and Thunar on Linux: opens a window with the selected documents in the list
- **Recursive folder scanning** for supported document types
- **30+ output formats**

## Popular Output Formats

HTML, Microsoft Word (docx), OpenDocument (odt), EPUB, PowerPoint (pptx), RTF, Markdown, LaTeX, Plain Text — plus many more in the Other section.

## Supported Input Formats

md, markdown, rst, tex, latex, html, htm, docx, odt, fodt, epub, txt, org, adoc, asciidoc, wiki, rtf, csv, tsv, json, xml, opml, ipynb, textile, t2t

## Requirements

- **macOS 14.6+**: separate builds for Apple Silicon (arm64) and Intel (x86_64)
- **Linux**: Debian 13, Ubuntu 26.04, Fedora 45 or newer, with GNOME 48 (GTK 4.18, libadwaita 1.7) or newer; x86_64 and aarch64

## Installing on Linux

Download `DocToDoc-<version>-linux-<arch>.tar.gz` from the release, unpack it and run `./install.sh`. It installs the Command Workshop engine packages when they are missing (with apt or dnf; `sudo` asks for your password once), copies DocToDoc.app to `~/Applications` and adds it to the app list.

On Linux there is no Quick Look preview, and the folder button shows the selected file in the file manager instead of Finder.

## Usage

1. Launch `DocToDoc.app` (or drop files/folders onto it)
2. Add documents using the **+** button
3. Select a document to see its info
4. Choose the output format and optional flavor variant
5. Click **Convert** and pick a destination folder
