#!/bin/bash
#
# make-mac-release.sh - builds the macOS apps of a DocToDoc release, one per architecture, signed
# with a Developer ID and ready to notarize.
#
# For each architecture (arm64 and x86_64 unless --arch names one) it makes
#   <dist root>/<version>/<arch>/DocToDoc.app
# where <version> is the CFBundleVersion of DocToDoc.app/Contents/Info.plist and the default dist
# root is ../../Development-Distributions/DocToDocApp-Distributions, relative to this repository:
#   1. copies DocToDoc.app from this repository
#   2. puts that architecture's pandoc in Contents/Helpers, the release the development bundle has
#      (update_pandoc.sh downloads it when the bundle's own pandoc is for the other architecture)
#   3. builds it with AppletBuilder: validation, the engine from this AppletBuilder, thinning to the
#      architecture, and signing with the Developer ID (hardened runtime, timestamp)
#   4. runs Tests/ against it, when this Mac can run that architecture (x86_64 on Apple silicon
#      needs Rosetta)
#   5. checks the signature and that every program in it is for that architecture only
# Notarizing, stapling and zipping are left to you; the summary prints the commands.
#
# Requirements
#   - AppletBuilder.app: $APPLETBUILDER (the app or its Contents/Resources/Agents/appletbuilder),
#     else ../OMC/Distribution/AppletBuilder.app beside this repository, else
#     /Applications/AppletBuilder.app
#   - a "Developer ID Application" identity in the keychain (--identity when there is more than one)
#   - pandoc in DocToDoc.app/Contents/Helpers for this Mac's architecture (Distribution/update_pandoc.sh)
#   - network, when a pandoc has to be downloaded
#
# Style: no `set -e`; every command's status is checked where it runs.

SCRIPT_DIR="$(CDPATH= cd -P -- "$(/usr/bin/dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -P -- "$SCRIPT_DIR/.." && pwd)"
if [ -z "$REPO_ROOT" ] || [ ! -f "$REPO_ROOT/DocToDoc.app/Contents/Info.plist" ]; then
    printf 'error: cannot find DocToDoc.app in the folder above %s\n' "$SCRIPT_DIR" >&2
    exit 1
fi
SOURCE_APP="$REPO_ROOT/DocToDoc.app"
APP_NAME="DocToDoc.app"
TESTS_DIR="$REPO_ROOT/Tests"
UPDATE_PANDOC="$SCRIPT_DIR/update_pandoc.sh"

DIST_ROOT="$REPO_ROOT/../../Development-Distributions/DocToDocApp-Distributions"
IDENTITY=""
ARCHES=""
FORCE="no"
SKIP_TESTS="no"
ALLOW_DIRTY="no"
# The app build_arch is making. die removes it, so a build that failed its tests or checks, or
# was interrupted, never sits in the release folder signed and looking finished.
BUILDING_APP=""

die() {
    printf 'error: %s\n' "$1" >&2
    if [ -n "$BUILDING_APP" ] && [ -e "$BUILDING_APP" ]; then
        /bin/rm -rf "$BUILDING_APP"
        local rm_status=$?
        if [ "$rm_status" -ne 0 ] || [ -e "$BUILDING_APP" ]; then
            printf 'error: could not remove the unfinished %s: delete it by hand\n' "$BUILDING_APP" >&2
        else
            printf 'removed the unfinished %s\n' "$BUILDING_APP" >&2
        fi
    fi
    exit 1
}
trap 'die "interrupted"' INT TERM HUP

warn() {
    printf 'warning: %s\n' "$1" >&2
}

step() {
    printf '\n==== %s ====\n' "$1"
}

show_help() {
    /bin/cat <<EOF
Usage: $0 [options]

Builds <dist root>/<version>/<arch>/$APP_NAME for arm64 and x86_64, signed with a Developer
ID and tested, ready to notarize. The version is DocToDoc.app's CFBundleVersion.

Options:
  --arch <arm64|x86_64>   build only this architecture (default: both)
  --identity <name>       signing identity (default: the keychain's only "Developer ID
                          Application" identity)
  --dist-root <folder>    output root (default: ../../Development-Distributions/DocToDocApp-Distributions)
  --force                 replace an app already built for this version and architecture
  --skip-tests            do not run Tests/ (a trial build only)
  --allow-dirty           build with uncommitted changes in DocToDoc.app or Tests/ (a trial build only)
  --help                  show this help

Environment:
  APPLETBUILDER           AppletBuilder.app, or its appletbuilder tool, to build with
EOF
}

require_value() {
    if [ -z "$2" ]; then
        die "$1 needs a value"
    fi
    case "$2" in
        --*) die "$1 needs a value (got the option $2)" ;;
    esac
}

while [ $# -gt 0 ]; do
    case "$1" in
        --help|-h) show_help; exit 0 ;;
        --arch)
            require_value "$1" "${2:-}"
            case "$2" in
                arm64|x86_64) ARCHES="$2" ;;
                *) die "--arch must be arm64 or x86_64, not $2" ;;
            esac
            shift 2
            ;;
        --identity) require_value "$1" "${2:-}"; IDENTITY="$2"; shift 2 ;;
        --dist-root) require_value "$1" "${2:-}"; DIST_ROOT="$2"; shift 2 ;;
        --force) FORCE="yes"; shift ;;
        --skip-tests) SKIP_TESTS="yes"; shift ;;
        --allow-dirty) ALLOW_DIRTY="yes"; shift ;;
        *) show_help >&2; die "unknown option: $1" ;;
    esac
done
if [ -z "$ARCHES" ]; then
    ARCHES="arm64 x86_64"
fi

# ---------------------------------------------------------------------------------------------
step "Checking"

VERSION="$(/usr/bin/plutil -extract CFBundleVersion raw -o - "$SOURCE_APP/Contents/Info.plist" 2>/dev/null)"
case "$VERSION" in
    ''|*[!0-9.]*) die "DocToDoc.app/Contents/Info.plist has no usable CFBundleVersion (got \"$VERSION\")" ;;
esac
printf 'DocToDoc %s\n' "$VERSION"

# Uncommitted changes would ship without a commit to tag. git is optional: a copy of the
# repository without it is built as it is, with a warning.
if [ -x /usr/bin/git ] && [ -d "$REPO_ROOT/.git" ]; then
    changes="$(/usr/bin/git -C "$REPO_ROOT" status --porcelain -- DocToDoc.app Tests 2>&1)"
    git_status=$?
    if [ "$git_status" -ne 0 ]; then
        die "git status failed: $changes"
    fi
    if [ -n "$changes" ]; then
        if [ "$ALLOW_DIRTY" = "yes" ]; then
            warn "uncommitted changes in DocToDoc.app or Tests/ (going on: --allow-dirty)"
        else
            printf '%s\n' "$changes" >&2
            die "uncommitted changes in DocToDoc.app or Tests/: commit them, or pass --allow-dirty for a trial"
        fi
    fi
else
    warn "not a git checkout: cannot check for uncommitted changes"
fi

# AppletBuilder: $APPLETBUILDER, else the development copy in ../OMC, else /Applications.
APPLETBUILDER_TOOL=""
for candidate in "${APPLETBUILDER:-}" "$REPO_ROOT/../OMC/Distribution/AppletBuilder.app" /Applications/AppletBuilder.app; do
    if [ -z "$candidate" ]; then
        continue
    fi
    if [ -d "$candidate" ] && [ -x "$candidate/Contents/Resources/Agents/appletbuilder" ]; then
        APPLETBUILDER_TOOL="$candidate/Contents/Resources/Agents/appletbuilder"
        break
    fi
    if [ -f "$candidate" ] && [ -x "$candidate" ]; then
        APPLETBUILDER_TOOL="$candidate"
        break
    fi
    if [ "$candidate" = "${APPLETBUILDER:-}" ]; then
        die "APPLETBUILDER is neither AppletBuilder.app nor its appletbuilder tool: $candidate"
    fi
done
if [ -z "$APPLETBUILDER_TOOL" ]; then
    die "no AppletBuilder.app: set APPLETBUILDER, or put it in ../OMC/Distribution or /Applications"
fi
APPLETBUILDER_APP="${APPLETBUILDER_TOOL%/Contents/Resources/Agents/appletbuilder}"
ab_version="$(/usr/bin/plutil -extract CFBundleVersion raw -o - "$APPLETBUILDER_APP/Contents/Info.plist" 2>/dev/null)"
printf 'AppletBuilder %s: %s\n' "${ab_version:-?}" "$APPLETBUILDER_APP"

# The signing identity: the one named, or the keychain's only Developer ID Application identity.
identities="$(/usr/bin/security find-identity -v -p codesigning 2>/dev/null | /usr/bin/sed -n 's/.*"\(Developer ID Application: .*\)".*/\1/p' | /usr/bin/awk '!seen[$0]++')"
if [ -z "$IDENTITY" ]; then
    identity_count="$(printf '%s' "$identities" | /usr/bin/grep -c .)"
    if [ "$identity_count" = "0" ]; then
        die "no \"Developer ID Application\" identity in the keychain (or the keychain is locked)"
    fi
    if [ "$identity_count" != "1" ]; then
        printf '%s\n' "$identities" >&2
        die "more than one \"Developer ID Application\" identity: name one with --identity"
    fi
    IDENTITY="$identities"
else
    case "$IDENTITY" in
        "Developer ID Application: "*) ;;
        *) die "--identity must be a \"Developer ID Application: ...\" identity, for notarization" ;;
    esac
    found="$(printf '%s\n' "$identities" | /usr/bin/grep -c -x -F -- "$IDENTITY")"
    if [ "$found" = "0" ]; then
        die "no identity \"$IDENTITY\" in the keychain"
    fi
fi
printf 'Identity: %s\n' "$IDENTITY"

# The pandoc release to ship: the one in the development bundle, which must run on this Mac.
HOST_ARCH="$(/usr/bin/uname -m)"
source_pandoc="$SOURCE_APP/Contents/Helpers/pandoc"
if [ ! -x "$source_pandoc" ]; then
    die "no pandoc in DocToDoc.app/Contents/Helpers: run Distribution/update_pandoc.sh"
fi
source_pandoc_arch="$(/usr/bin/lipo -archs "$source_pandoc" 2>/dev/null)"
if [ "$source_pandoc_arch" != "$HOST_ARCH" ]; then
    die "the pandoc in DocToDoc.app/Contents/Helpers is for \"$source_pandoc_arch\", not this Mac ($HOST_ARCH): run Distribution/update_pandoc.sh"
fi
pandoc_banner="$("$source_pandoc" --version 2>/dev/null | /usr/bin/head -1)"
PANDOC_VERSION="${pandoc_banner#pandoc }"
case "$PANDOC_VERSION" in
    ''|*[!0-9.]*) die "cannot read the bundled pandoc's version (got \"$pandoc_banner\")" ;;
esac
printf 'pandoc %s\n' "$PANDOC_VERSION"

# Which architectures can run here, for the tests.
can_run_arch() {
    if [ "$1" = "$HOST_ARCH" ]; then
        return 0
    fi
    if [ "$1" = "x86_64" ] && [ "$HOST_ARCH" = "arm64" ]; then
        /usr/bin/arch -x86_64 /usr/bin/true >/dev/null 2>&1
        local rosetta_status=$?
        return "$rosetta_status"
    fi
    return 1
}

/bin/mkdir -p "$DIST_ROOT"
mkdir_status=$?
if [ "$mkdir_status" -ne 0 ]; then
    die "cannot create the dist root $DIST_ROOT"
fi
DIST_ROOT="$(CDPATH= cd -P -- "$DIST_ROOT" && pwd)"
RELEASE_DIR="$DIST_ROOT/$VERSION"
printf 'Output: %s\n' "$RELEASE_DIR"

for arch in $ARCHES; do
    if [ -e "$RELEASE_DIR/$arch/$APP_NAME" ] && [ "$FORCE" != "yes" ]; then
        die "$RELEASE_DIR/$arch/$APP_NAME exists: pass --force to replace it"
    fi
done

# ---------------------------------------------------------------------------------------------
# build_arch <arch>: steps 1-5 for one architecture.
build_arch() {
    local arch="$1"
    local arch_dir="$RELEASE_DIR/$arch"
    local app="$arch_dir/$APP_NAME"

    step "$arch: copying $APP_NAME"
    if [ -e "$app" ]; then
        /bin/rm -rf "$app"
        local rm_status=$?
        if [ "$rm_status" -ne 0 ] || [ -e "$app" ]; then
            die "cannot remove the earlier build $app"
        fi
    fi
    BUILDING_APP="$app"
    /bin/mkdir -p "$arch_dir"
    local mkdir_status=$?
    if [ "$mkdir_status" -ne 0 ]; then
        die "cannot create $arch_dir"
    fi
    /usr/bin/ditto "$SOURCE_APP" "$app"
    local ditto_status=$?
    if [ "$ditto_status" -ne 0 ]; then
        die "cannot copy $SOURCE_APP to $app"
    fi
    # Finder's folder settings would be sealed into the signature and shipped.
    /usr/bin/find "$app" -name .DS_Store -type f -delete

    step "$arch: pandoc $PANDOC_VERSION"
    local pandoc="$app/Contents/Helpers/pandoc"
    local pandoc_arch="$(/usr/bin/lipo -archs "$pandoc" 2>/dev/null)"
    if [ "$pandoc_arch" = "$arch" ]; then
        printf 'the bundle has it\n'
    else
        "$UPDATE_PANDOC" --app="$app" --arch="$arch" --version="$PANDOC_VERSION" --no-sign
        local update_status=$?
        if [ "$update_status" -ne 0 ]; then
            die "update_pandoc.sh could not put pandoc $PANDOC_VERSION ($arch) in $app (status $update_status)"
        fi
        # update_pandoc.sh refreshes the license text from the release it installs; a change
        # means the repository's copy belongs to another release.
        local copyright_differs
        /usr/bin/cmp -s "$SOURCE_APP/Contents/Resources/PANDOC-COPYRIGHT.txt" "$app/Contents/Resources/PANDOC-COPYRIGHT.txt"
        copyright_differs=$?
        if [ "$copyright_differs" -ne 0 ]; then
            die "PANDOC-COPYRIGHT.txt of pandoc $PANDOC_VERSION differs from the repository's: run Distribution/update_pandoc.sh and commit it"
        fi
    fi

    step "$arch: building with AppletBuilder"
    # --force: the engine (Command.framework and the executable) always comes from this
    # AppletBuilder. Without it, build keeps the bundle's own engine when the versions are
    # equal, which could ship a local engine build left in the development bundle.
    "$APPLETBUILDER_TOOL" build "$app" --thin "$arch" --identity "$IDENTITY" --force
    local build_status=$?
    # Validation warnings leave the status at 0; 2 is a usage error, 1 a failed build.
    if [ "$build_status" -ne 0 ]; then
        die "appletbuilder build failed for $arch (status $build_status)"
    fi

    step "$arch: testing"
    if [ "$SKIP_TESTS" = "yes" ]; then
        warn "tests skipped (--skip-tests)"
    elif [ ! -d "$TESTS_DIR" ]; then
        die "no Tests/ beside DocToDoc.app"
    else
        local can_run
        can_run_arch "$arch"
        can_run=$?
        if [ "$can_run" -ne 0 ]; then
            warn "this Mac cannot run $arch: its tests are skipped"
        else
            "$APPLETBUILDER_TOOL" test "$app" --tests "$TESTS_DIR"
            local test_status=$?
            if [ "$test_status" -ne 0 ]; then
                die "the tests failed for $arch (status $test_status)"
            fi
        fi
    fi

    step "$arch: checking"
    /usr/bin/codesign --verify --deep --strict "$app"
    local verify_status=$?
    if [ "$verify_status" -ne 0 ]; then
        die "the signature of $app does not verify"
    fi
    local signature
    signature="$(/usr/bin/codesign -d --verbose=2 "$app" 2>&1)"
    local display_status=$?
    if [ "$display_status" -ne 0 ]; then
        die "cannot read the signature of $app: $signature"
    fi
    case "$signature" in
        *"Authority=Developer ID Application:"*) ;;
        *) die "$app is not signed with a Developer ID Application identity" ;;
    esac
    case "$signature" in
        *"(runtime)"*) ;;
        *) die "$app is not signed with the hardened runtime, which notarization requires" ;;
    esac
    case "$signature" in
        *"Timestamp="*) ;;
        *) die "$app has no secure timestamp, which notarization requires" ;;
    esac
    # pandoc is signed on its own, and notarization needs the hardened runtime on it too.
    local pandoc_signature
    pandoc_signature="$(/usr/bin/codesign -d --verbose=2 "$app/Contents/Helpers/pandoc" 2>&1)"
    local pandoc_display_status=$?
    if [ "$pandoc_display_status" -ne 0 ]; then
        die "cannot read the signature of Contents/Helpers/pandoc: $pandoc_signature"
    fi
    case "$pandoc_signature" in
        *"(runtime)"*) ;;
        *) die "Contents/Helpers/pandoc is not signed with the hardened runtime" ;;
    esac

    # Every Mach-O file in the bundle must be for this architecture alone; lipo reads nothing
    # from the other files (scripts, data) and they are skipped.
    local wrong=""
    local file
    local file_arch
    while IFS= read -r file; do
        file_arch="$(/usr/bin/lipo -archs "$file" 2>/dev/null)"
        if [ -n "$file_arch" ] && [ "$file_arch" != "$arch" ]; then
            wrong="$wrong
  $file: $file_arch"
        fi
    done <<EOF
$(/usr/bin/find "$app" -type f \( -perm +111 -o -name '*.dylib' -o -name '*.so' \))
EOF
    if [ -n "$wrong" ]; then
        die "programs in $app not thinned to $arch:$wrong"
    fi
    printf 'signed by %s, hardened runtime, all programs %s\n' "$IDENTITY" "$arch"
    BUILDING_APP=""
}

for arch in $ARCHES; do
    build_arch "$arch"
done

# ---------------------------------------------------------------------------------------------
step "Done"
for arch in $ARCHES; do
    printf '  %s\n' "$RELEASE_DIR/$arch/$APP_NAME"
done
/bin/cat <<EOF

To notarize and staple one (with your notarytool keychain profile), in its folder:
  /usr/bin/ditto -c -k --keepParent $APP_NAME DocToDoc_<arch>_$VERSION.zip
  /usr/bin/xcrun notarytool submit DocToDoc_<arch>_$VERSION.zip --keychain-profile <profile> --wait
  /usr/bin/xcrun stapler staple $APP_NAME
then zip the stapled app again for the release.
EOF
exit 0
