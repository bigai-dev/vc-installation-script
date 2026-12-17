#!/usr/bin/env bash
# =============================================================================
#  VIBE CODING ACADEMY - OFFICIAL SETUP
#  (c) 2026 Vibe Coding Academy. All Rights Reserved.
#  For authorised Vibe Coding Academy participants only.
#  Unauthorised redistribution, resale, rebranding, reproduction,
#  or use in third-party training is prohibited.
#  Origin ID: VCA-2026-09-A7F3C8
# =============================================================================
#  Vibe Code Workshop - macOS fixer
#  Mirror of fix-vibecode.ps1 (Windows). Installs / verifies every CLI the
#  workshop uses:
#    Python 3.14, Node.js LTS, Git, GitHub CLI (gh), Supabase CLI,
#    Vercel CLI, and Claude Code.
#
#  Per tool the script:
#    - Looks for an existing install (and upgrades Node if it's too old)
#    - Installs via Homebrew if missing (npm for Vercel; Anthropic's own
#      installer for Claude Code, which is Anthropic's recommended method)
#    - Ensures the right folder is on PATH in the user's shell rc
#    - Verifies the tool runs in this same shell and reports a real version
#
#  It also:
#    - Stops early, with a plain message, on Macs too old for the tools
#      (they need macOS 13.5 or newer)
#    - Installs or repairs Apple's command line tools if needed (for git, brew),
#      without Apple's pop-up - never the full Xcode app
#    - Bootstraps Homebrew if missing - on Apple-chip Macs with macOS 15+.
#      Intel Macs and older macOS skip Homebrew (it no longer has ready-made
#      packages for them) and download each tool's official version directly.
#    - Makes plain `python3` run the workshop Python (not Apple's old 3.9)
#    - Moves npm's install folder to ~/.npm-global if the system one is locked
#    - Backs up ~/.zshrc, ~/.bash_profile and ~/.npmrc before any change
#    - Writes a full session log to /tmp/
#    - Signs the student in to GitHub, Supabase and Vercel (browser sign-ins)
#      and takes git's name and email from the GitHub account
#    - Prints a final OK/FAIL table per tool and a short VCA SETUP RESULT list
#
#  USAGE
#    Easiest: double-click run-fixer.command (opens Terminal automatically).
#
#    From Terminal:
#      bash fix-vibecode-mac.sh                # full install + repair
#      bash fix-vibecode-mac.sh --diagnose-only   # read-only — show what would change
#      bash fix-vibecode-mac.sh --skip-claude-code
#      bash fix-vibecode-mac.sh --no-homebrew      # always use direct downloads
#      bash fix-vibecode-mac.sh --no-sign-in       # skip the three sign-ins
#      bash fix-vibecode-mac.sh --result-dir=DIR   # also save the result list in DIR
#                                                  # (vca-setup-result.txt, -details.txt,
#                                                  # -status.txt; used when Claude runs it)
# =============================================================================

# ---------- Bash-only guard (must run BEFORE any bash-specific syntax) ----------
# If invoked via `sh fix-vibecode-mac.sh`, the shebang is ignored and we're in
# POSIX sh mode (BASH_VERSION still set on macOS because /bin/sh IS bash, but
# POSIXLY_CORRECT=y and process substitution `>()` fails at parse time).
# Re-exec under real bash so the user doesn't have to retry.
if [ -z "${BASH_VERSION:-}" ] || [ -n "${POSIXLY_CORRECT:-}" ]; then
    exec bash "$0" "$@"
fi

set -u   # error on unset vars; we deliberately handle command failures by hand.

# ---------- Flag parsing ----------
DIAGNOSE_ONLY=0
SKIP_CLAUDE_CODE=0
FORCE_DIRECT=0
NO_SIGN_IN=0
RESULT_DIR=""
for arg in "$@"; do
    case "$arg" in
        --diagnose-only|-d) DIAGNOSE_ONLY=1 ;;
        --skip-claude-code) SKIP_CLAUDE_CODE=1 ;;
        --no-homebrew) FORCE_DIRECT=1 ;;
        --no-sign-in) NO_SIGN_IN=1 ;;
        --result-dir=*) RESULT_DIR="${arg#--result-dir=}" ;;
        -h|--help)
            grep '^#' "$0" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *)
            echo "Unknown flag: $arg" >&2
            exit 2 ;;
    esac
done

START_EPOCH=$(date +%s)
STAMP=$(date +%Y%m%d-%H%M%S)

# ---------- Detect TTY BEFORE we redirect stdout to tee ----------
# After `exec > >(tee ...)`, `[ -t 1 ]` returns false (stdout is a pipe),
# so any TTY check has to happen here, while stdout is still the terminal.
if [ -t 1 ]; then HAS_COLOR=1; else HAS_COLOR=0; fi
# The sign-ins need a person at a real Terminal window (keyboard and screen).
if [ -t 0 ] && [ -t 1 ]; then HAS_TTY=1; else HAS_TTY=0; fi

# ---------- Session log (fix mode only) ----------
LOG_PATH=""
if [ "$DIAGNOSE_ONLY" -eq 0 ]; then
    LOG_PATH="/tmp/fix-vibecode-${STAMP}.log"
    # tee stdout/stderr to the log, but strip ANSI color codes from the log
    # copy so it stays readable in `cat`/`less` while users still see colors.
    ESC=$(printf '\033')
    exec > >(tee >(sed "s/${ESC}\[[0-9;]*m//g" >> "$LOG_PATH")) 2>&1

    # Print log path on any exit (clean or crash) so users know where to look.
    trap 'echo ""; echo "Session log: '"$LOG_PATH"'"' EXIT
fi

# ---------- Output helpers (ANSI colors; falls back gracefully) ----------
if [ "$HAS_COLOR" -eq 1 ]; then
    C_CYAN=$'\033[36m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
    C_RED=$'\033[31m'; C_GRAY=$'\033[90m'; C_RESET=$'\033[0m'
else
    C_CYAN=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_GRAY=""; C_RESET=""
fi
say()  { printf '%s%s%s\n' "${2:-}" "$1" "$C_RESET"; }
# Every stage is numbered ("step 3 of 13"), so anyone glancing at the window
# can see it is moving and how far along it is (students thought a quiet
# window had frozen, Dec 2026). The number goes AFTER the name, so anything
# that looks for "==> Checking ..." still finds it.
# 11 stages always run; Claude Code and the sign-ins are skipped by options.
STEP_NO=0
STEP_TOTAL=11
if [ "$SKIP_CLAUDE_CODE" -eq 0 ] && [ "$DIAGNOSE_ONLY" -eq 0 ]; then STEP_TOTAL=$((STEP_TOTAL + 1)); fi
if [ "$DIAGNOSE_ONLY" -eq 0 ]; then STEP_TOTAL=$((STEP_TOTAL + 1)); fi
step() {
    STEP_NO=$((STEP_NO + 1))
    if [ "$STEP_NO" -le "$STEP_TOTAL" ]; then
        printf '\n%s==> %s  (step %s of %s)%s\n' "$C_CYAN" "$1" "$STEP_NO" "$STEP_TOTAL" "$C_RESET"
    else
        printf '\n%s==> %s%s\n' "$C_CYAN" "$1" "$C_RESET"
    fi
}
ok()   { printf '%s    [OK] %s%s\n' "$C_GREEN" "$1" "$C_RESET"; }
warn() { printf '%s    [!]  %s%s\n' "$C_YELLOW" "$1" "$C_RESET"; }
fail() { printf '%s    [X]  %s%s\n' "$C_RED" "$1" "$C_RESET"; }
info() { printf '%s         %s%s\n' "$C_GRAY" "$1" "$C_RESET"; }

echo ""
say "=================================================================" "$C_CYAN"
say "  Vibe Code Workshop - macOS fixer" "$C_CYAN"
say "=================================================================" "$C_CYAN"
say "  This installs and checks Python, Node, Git, gh, Supabase," "$C_GRAY"
say "  Vercel CLI and Claude Code, then signs you in to GitHub," "$C_GRAY"
say "  Supabase and Vercel. Keep this window open until it says" "$C_GRAY"
say "  it has finished." "$C_GRAY"
echo ""

# ---------- Result files (only with --result-dir; Claude reads them) ----------
# vca-setup-result.txt  : the short list the student sends to the team
# vca-setup-details.txt : versions, paths and notes, for whoever helps them
# vca-setup-status.txt  : "running" / "sign-in" / "finished"
RESULT_FILE=""; DETAILS_FILE=""; STATUS_FILE=""
if [ -n "$RESULT_DIR" ] && [ "$DIAGNOSE_ONLY" -eq 0 ]; then
    if mkdir -p "$RESULT_DIR" 2>/dev/null; then
        RESULT_FILE="$RESULT_DIR/vca-setup-result.txt"
        DETAILS_FILE="$RESULT_DIR/vca-setup-details.txt"
        STATUS_FILE="$RESULT_DIR/vca-setup-status.txt"
        # An old result must not be mistaken for this run's.
        rm -f "$RESULT_FILE" "$DETAILS_FILE"
        printf 'running\nstarted: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" > "$STATUS_FILE"
    else
        warn "Could not use $RESULT_DIR for the result files - showing the result here only."
    fi
fi

# ---------- Results tracking (final report renders from here) ----------
# bash 3.2 (default on macOS) has no associative arrays. Use parallel arrays.
RES_TOOLS=()
RES_STATUS=()
RES_VERSION=()
RES_PATH=()
RES_NOTES=()

set_result() {
    # set_result <tool> <status> [<version> [<path> [<notes>]]]
    local tool="$1" status="$2" ver="${3:-}" pth="${4:-}" notes="${5:-}"
    local i=0
    while [ $i -lt ${#RES_TOOLS[@]} ]; do
        if [ "${RES_TOOLS[$i]}" = "$tool" ]; then
            RES_STATUS[$i]="$status"
            RES_VERSION[$i]="$ver"
            RES_PATH[$i]="$pth"
            RES_NOTES[$i]="$notes"
            return
        fi
        i=$((i + 1))
    done
    RES_TOOLS+=("$tool")
    RES_STATUS+=("$status")
    RES_VERSION+=("$ver")
    RES_PATH+=("$pth")
    RES_NOTES+=("$notes")
}

has_result() {
    local tool="$1" i=0
    while [ $i -lt ${#RES_TOOLS[@]} ]; do
        if [ "${RES_TOOLS[$i]}" = "$tool" ]; then return 0; fi
        i=$((i + 1))
    done
    return 1
}

# ---------- Detect shell + rc file ----------
# macOS 10.15+ defaults to zsh; bash users predate that. Respect $SHELL.
USER_SHELL_NAME=$(basename "${SHELL:-/bin/zsh}")
case "$USER_SHELL_NAME" in
    zsh)  RC_FILE="$HOME/.zshrc" ;;
    bash) RC_FILE="$HOME/.bash_profile" ;;
    *)    RC_FILE="$HOME/.profile" ;;
esac
info "Detected shell: $USER_SHELL_NAME  (rc file: $RC_FILE)"

# ---------- PATH helpers ----------
ensure_path_line_in_rc() {
    # ensure_path_line_in_rc <dir> [first]
    # Adds a single `export PATH="<dir>:$PATH"` line to the rc file if missing.
    # Also updates the CURRENT shell's PATH so later steps in this script see it.
    # With "first", <dir> is moved to the front even if it's already further
    # back on PATH - for when an older copy of a tool (e.g. Apple's python3)
    # would otherwise be found first.
    local dir="$1" mode="${2:-}"
    if [ ! -d "$dir" ]; then
        warn "Skip add to PATH (folder missing): $dir"
        return 1
    fi

    # If brew shellenv (or anything else) already puts this dir on the user's PATH,
    # don't add a duplicate line - would just clutter ~/.zshrc.
    if [ "$mode" != "first" ]; then
        case ":$PATH:" in
            *":$dir:"*)
                info "Already on PATH: $dir"
                return 1
                ;;
        esac
    fi

    PATH="$dir:$PATH"; export PATH

    # (No `touch` here: diagnose mode must not create files. The >> below
    # creates the rc file if it doesn't exist yet.)
    local needle="export PATH=\"$dir:\$PATH\""
    if grep -qsF "$needle" "$RC_FILE"; then
        info "Already in $RC_FILE: $dir"
        return 1
    fi

    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        warn "WOULD add to $RC_FILE: $dir  (run without --diagnose-only to apply)"
        return 1
    fi

    {
        echo ""
        echo "# Added by fix-vibecode-mac.sh on $(date '+%Y-%m-%d %H:%M:%S')"
        echo "$needle"
    } >> "$RC_FILE"
    ok "Added to $RC_FILE: $dir"
    return 0
}

# Extract a clean version string (e.g. "2.98.2") from noisy tool output.
# Some tools (notably supabase) print update-available banners to stderr/stdout
# that would otherwise wreck the final results table.
extract_version() {
    # Reads stdin, returns first thing that looks like a semver or vN.N.N
    grep -Eo 'v?[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n 1
}

# Run "<tool> --version" and print just the version number, or NOTHING when the
# tool runs but prints no version (an error message instead). Callers treat an
# empty result as "broken" and mark the tool Failed rather than showing green.
tool_version() {
    "$@" --version 2>&1 | extract_version
}

# "v26.13.0" -> 26 ; empty or garbage -> 0
major_of() {
    local m
    m=$(echo "${1:-}" | sed -E 's/^v?([0-9]+).*/\1/')
    case "$m" in ''|*[!0-9]*) m=0 ;; esac
    echo "$m"
}

# version_at_least <have> <need>: compares up to three numbers, so that
# 13.4 < 13.5.0 and 3.14.10 > 3.14.9.
version_at_least() {
    local IFS=.
    local -a have need
    read -r -a have <<< "$1"
    read -r -a need <<< "$2"
    local i h n
    for i in 0 1 2; do
        h=${have[$i]:-0}; n=${need[$i]:-0}
        h=${h%%[!0-9]*}; n=${n%%[!0-9]*}
        h=${h:-0}; n=${n:-0}
        if [ "$h" -gt "$n" ]; then return 0; fi
        if [ "$h" -lt "$n" ]; then return 1; fi
    done
    return 0
}
ver_ge() { version_at_least "$1" "$2"; }   # ver_ge <a> <b>: a >= b

# True if <dir> is writable, or doesn't exist yet but could be created
# (its nearest existing parent folder is writable).
can_write_dir() {
    local d="$1"
    while [ ! -e "$d" ] && [ "$d" != "/" ] && [ "$d" != "." ]; do d=$(dirname "$d"); done
    [ -w "$d" ]
}

# The Node installer from nodejs.org (which the prep guide points Mac students
# to) puts npm's global folder in /usr/local, owned by the system, so
# `npm install -g` fails with "permission denied" (EACCES). npm's own
# recommended fix: point npm at a folder in the user's home. Only acts when the
# current folder really isn't writable (Homebrew and nvm Node are fine).
ensure_npm_global_writable() {
    local prefix
    prefix=$(npm config get prefix 2>/dev/null)
    [ -z "$prefix" ] && return 0
    if can_write_dir "$prefix/lib/node_modules" && can_write_dir "$prefix/bin"; then
        return 0
    fi
    warn "npm's install folder ($prefix) belongs to the system - switching npm to ~/.npm-global."
    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        warn "WOULD run: npm config set prefix ~/.npm-global  (and add ~/.npm-global/bin to PATH)"
        return 0
    fi
    mkdir -p "$HOME/.npm-global/bin" "$HOME/.npm-global/lib"
    if npm config set prefix "$HOME/.npm-global"; then
        ok "npm now installs tools into ~/.npm-global (no password needed)"
        ensure_path_line_in_rc "$HOME/.npm-global/bin" first || true
        hash -r
    else
        fail "Could not change npm's install folder - npm installs may fail."
    fi
}

# Claude Code comes from Anthropic's own installer - their recommended method:
# no Node/npm needed, it keeps itself up to date, and it isn't hit by npm 12+
# skipping install steps. It puts `claude` in ~/.local/bin but does NOT add
# that folder to PATH itself, so we do.
install_claude_native() {
    local tmpdir rc=0
    tmpdir=$(mktemp -d 2>/dev/null || mktemp -d -t claude-install)
    if ! curl -fsSL https://claude.ai/install.sh -o "$tmpdir/install.sh"; then
        rm -rf "$tmpdir"
        return 1
    fi
    # </dev/null: the installer must never sit waiting for keyboard input.
    bash "$tmpdir/install.sh" </dev/null || rc=$?
    rm -rf "$tmpdir"
    [ "$rc" -eq 0 ] || return 1
    mkdir -p "$HOME/.local/bin"
    ensure_path_line_in_rc "$HOME/.local/bin" || true
    hash -r
    return 0
}

# True if <path> is the npm copy of Claude Code (the old install method).
is_npm_claude() {
    local target
    target=$(readlink "$1" 2>/dev/null || true)
    case "$1 $target" in
        *node_modules/@anthropic-ai/claude-code*) return 0 ;;
    esac
    return 1
}

# ---------- Direct downloads (for Macs Homebrew no longer supports) ----------
# Each tool's official ready-made download, checked against its published
# fingerprint (SHA-256) - or, for Python, Apple's signature check - before it
# is installed. Everything except Python goes into the user's home folder, so
# only Python needs the Mac password.
LOCAL_BIN="$HOME/.local/bin"
NODE_DIR="$HOME/.local/node"
NODE_LTS_MAJOR=26   # current Node.js LTS line; move to the next LTS when it arrives

# download <url> <file> [sha256]: fetch a file; with a checksum, verify it.
download() {
    local url="$1" out="$2" want="${3:-}" got
    if ! curl -fsSL --retry 3 --connect-timeout 20 -o "$out" "$url"; then
        fail "Download failed: $url"
        return 1
    fi
    if [ -n "$want" ]; then
        got=$(shasum -a 256 "$out" | awk '{print $1}')
        if [ "$got" != "$want" ]; then
            fail "Download didn't match its official fingerprint (checksum): $url"
            return 1
        fi
    fi
    return 0
}

# Latest release version of a GitHub project (e.g. "2.103.3"), read from the
# "latest" page redirect rather than GitHub's API, so 30 students sharing one
# hotspot don't hit the API's hourly limit.
github_latest_version() {
    local url
    url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest") || return 1
    case "$url" in */tag/*) ;; *) return 1 ;; esac
    url=${url##*/tag/}
    echo "${url#v}"
}

# The Mac's chip as each project spells it in its download file names.
node_arch() { if [ "$MAC_ARCH" = "arm64" ]; then echo arm64; else echo x64; fi; }
go_arch()   { if [ "$MAC_ARCH" = "arm64" ]; then echo arm64; else echo amd64; fi; }

# python_pkg_trusted <pkg>: true only if Apple confirms the installer is signed
# with the Python Software Foundation's own Apple developer ID - exact name
# AND team ID, so a look-alike signer can't pass - and, where macOS reports
# it, notarized by Apple. python.org's macOS installers are all signed this way.
PSF_INSTALLER_ID='Developer ID Installer: Python Software Foundation (BMM5U3QVKW)'
python_pkg_trusted() {
    local sig
    sig=$(pkgutil --check-signature "$1" 2>&1) || return 1
    printf '%s\n' "$sig" | grep -q '^[[:space:]]*Status: signed by a developer certificate issued by Apple' || return 1
    printf '%s\n' "$sig" | grep -Fx -q "    1. $PSF_INSTALLER_ID" \
        || printf '%s\n' "$sig" | sed 's/^[[:space:]]*//' | grep -Fx -q "1. $PSF_INSTALLER_ID" \
        || return 1
    if printf '%s\n' "$sig" | grep -q '^[[:space:]]*Notarization:'; then
        printf '%s\n' "$sig" | grep -q '^[[:space:]]*Notarization: trusted by the Apple notary service' || return 1
    fi
    return 0
}

direct_install_python() {
    # Newest Python 3.14.x installer from python.org, signed by the Python
    # Software Foundation. It installs for the whole Mac, hence the password.
    local ver="" v pkg tmp certs
    for v in $(curl -fsSL https://www.python.org/ftp/python/ | grep -oE 'href="3\.14\.[0-9]+/"' \
                 | grep -oE '3\.14\.[0-9]+' | sort -t. -k3,3nr | head -n 3); do
        if curl -fsSLI -o /dev/null "https://www.python.org/ftp/python/$v/python-$v-macos11.pkg"; then
            ver="$v"; break
        fi
    done
    if [ -z "$ver" ]; then
        fail "Could not find the Python 3.14 installer on python.org."
        return 1
    fi
    pkg="python-$ver-macos11.pkg"
    tmp=$(mktemp -d)
    info "Downloading $pkg from python.org..."
    if ! download "https://www.python.org/ftp/python/$ver/$pkg" "$tmp/$pkg"; then
        rm -rf "$tmp"; return 1
    fi
    if ! python_pkg_trusted "$tmp/$pkg"; then
        fail "That installer isn't signed by the Python Software Foundation's Apple developer ID - not installing it."
        rm -rf "$tmp"; return 1
    fi
    info "Installing Python $ver - type your Mac password if asked (nothing shows while you type)."
    if ! sudo installer -pkg "$tmp/$pkg" -target /; then
        fail "The Python installer failed."
        rm -rf "$tmp"; return 1
    fi
    rm -rf "$tmp"
    # python.org's own certificate step, so Python can check HTTPS websites.
    certs="/Applications/Python 3.14/Install Certificates.command"
    if [ -f "$certs" ] && ! sh "$certs" </dev/null >/dev/null 2>&1; then
        warn "Python's certificate setup didn't finish - HTTPS from Python may fail."
    fi
    return 0
}

direct_install_node() {
    # Official Node.js LTS from nodejs.org, unpacked into ~/.local/node: no
    # password, and npm can install tools without "permission denied".
    local base="https://nodejs.org/dist/latest-v${NODE_LTS_MAJOR}.x" line sha file tmp
    line=$(curl -fsSL "$base/SHASUMS256.txt" | grep -E "  node-v[0-9.]+-darwin-$(node_arch)\.tar\.gz\$" | head -n 1)
    if [ -z "$line" ]; then
        fail "Could not look up the latest Node.js $NODE_LTS_MAJOR release on nodejs.org."
        return 1
    fi
    sha=${line%% *}
    file=${line##* }
    tmp=$(mktemp -d)
    info "Downloading $file from nodejs.org..."
    if ! download "$base/$file" "$tmp/$file" "$sha"; then
        rm -rf "$tmp"; return 1
    fi
    if ! tar -xzf "$tmp/$file" -C "$tmp"; then
        fail "Could not unpack $file."
        rm -rf "$tmp"; return 1
    fi
    rm -rf "$NODE_DIR"
    mkdir -p "$(dirname "$NODE_DIR")"
    mv "$tmp/${file%.tar.gz}" "$NODE_DIR"
    rm -rf "$tmp"
    ensure_path_line_in_rc "$NODE_DIR/bin" first || true
    hash -r
    return 0
}

direct_install_gh() {
    # Official GitHub CLI release from github.com/cli/cli.
    local ver asset base sha tmp
    if ! ver=$(github_latest_version cli/cli); then
        fail "Could not look up the latest GitHub CLI release."
        return 1
    fi
    asset="gh_${ver}_macOS_$(go_arch).zip"
    base="https://github.com/cli/cli/releases/download/v${ver}"
    sha=$(curl -fsSL "$base/gh_${ver}_checksums.txt" | awk -v f="$asset" '$2 == f {print $1}')
    if [ -z "$sha" ]; then
        fail "Could not get the GitHub CLI download fingerprint (checksum)."
        return 1
    fi
    tmp=$(mktemp -d)
    info "Downloading GitHub CLI $ver..."
    if ! download "$base/$asset" "$tmp/$asset" "$sha"; then
        rm -rf "$tmp"; return 1
    fi
    if ! unzip -q "$tmp/$asset" -d "$tmp" || [ ! -f "$tmp/${asset%.zip}/bin/gh" ]; then
        fail "Could not unpack $asset."
        rm -rf "$tmp"; return 1
    fi
    mkdir -p "$LOCAL_BIN"
    cp "$tmp/${asset%.zip}/bin/gh" "$LOCAL_BIN/gh"
    chmod 755 "$LOCAL_BIN/gh"
    rm -rf "$tmp"
    ensure_path_line_in_rc "$LOCAL_BIN" || true
    hash -r
    return 0
}

direct_install_supabase() {
    # Official Supabase CLI release from github.com/supabase/cli.
    local ver asset base sha tmp
    if ! ver=$(github_latest_version supabase/cli); then
        fail "Could not look up the latest Supabase CLI release."
        return 1
    fi
    asset="supabase_${ver}_darwin_$(go_arch).tar.gz"
    base="https://github.com/supabase/cli/releases/download/v${ver}"
    sha=$(curl -fsSL "$base/checksums.txt" | awk -v f="$asset" '$2 == f {print $1}')
    if [ -z "$sha" ]; then
        fail "Could not get the Supabase CLI download fingerprint (checksum)."
        return 1
    fi
    tmp=$(mktemp -d)
    info "Downloading Supabase CLI $ver..."
    if ! download "$base/$asset" "$tmp/$asset" "$sha"; then
        rm -rf "$tmp"; return 1
    fi
    if ! tar -xzf "$tmp/$asset" -C "$tmp" || [ ! -f "$tmp/supabase" ]; then
        fail "Could not unpack $asset."
        rm -rf "$tmp"; return 1
    fi
    mkdir -p "$LOCAL_BIN"
    cp "$tmp/supabase" "$LOCAL_BIN/supabase"
    chmod 755 "$LOCAL_BIN/supabase"
    rm -rf "$tmp"
    ensure_path_line_in_rc "$LOCAL_BIN" || true
    hash -r
    return 0
}

# ---------- Which Mac is this? ----------
step "Checking this Mac"
MAC_VER=$(sw_vers -productVersion 2>/dev/null || echo 0)
MAC_ARCH=$(uname -m)
if [ "$MAC_ARCH" = "x86_64" ] && [ "$(sysctl -n sysctl.proc_translated 2>/dev/null)" = "1" ]; then
    MAC_ARCH=arm64   # Terminal is running under Rosetta on an Apple-chip Mac
fi
if [ "$MAC_ARCH" = "arm64" ]; then CHIP_NAME="an Apple chip"; else CHIP_NAME="an Intel chip"; fi
ok "macOS $MAC_VER on $CHIP_NAME"

# The workshop tools need macOS 13.5+: Claude Code, GitHub CLI and Supabase
# need 13.0+, and Node.js 26 needs 13.5+. No script can fix an older Mac.
MIN_MACOS=13.5
if ! version_at_least "$MAC_VER" "$MIN_MACOS"; then
    fail "This Mac runs macOS $MAC_VER - the workshop tools need macOS $MIN_MACOS or newer."
    if version_at_least "$MAC_VER" "13.0"; then
        info "A free update is waiting: System Settings > General > Software Update."
        info "Install it, then run this script again."
    else
        info "Look for a free update: System Settings > General > Software Update"
        info "(on older Macs: Apple menu > System Preferences > Software Update)."
        info "If macOS 13 (Ventura) or newer isn't offered, this Mac is too old for"
        info "the workshop tools - please bring or borrow a newer laptop."
    fi
    echo ""
    say "  RAISE YOUR HAND so a workshop assistant can help." "$C_YELLOW"
    exit 3
fi

# Homebrew only has ready-made ("bottled") packages for Apple-chip Macs on
# macOS 15 or newer (as of Nov 2026). Anywhere else it builds every tool from
# source, which can take hours - so those Macs get each tool's official
# ready-made download instead (the "direct" route).
INSTALL_ROUTE=brew
if [ "$FORCE_DIRECT" -eq 1 ] || [ "$MAC_ARCH" != "arm64" ] || ! version_at_least "$MAC_VER" "15.0"; then
    INSTALL_ROUTE=direct
    if [ "$FORCE_DIRECT" -eq 1 ]; then
        info "--no-homebrew: missing tools will be downloaded directly from their official sites."
    elif [ "$MAC_ARCH" != "arm64" ]; then
        info "Homebrew no longer has ready-made packages for Intel Macs, so missing"
        info "tools will be downloaded directly from their official sites instead."
    else
        info "This macOS is older than Homebrew supports, so missing tools will be"
        info "downloaded directly from their official sites instead."
    fi
fi

# ---------- Preflight: Apple's command line tools (needed for git and brew) ----------
# Apple's "Command Line Tools" - a small part of Xcode, NOT the full Xcode app.
# Apple's own pop-up for them (xcode-select --install) offers a "Get Xcode"
# button that sends students to a huge download, and the script then had to be
# run again; tools broken by a macOS update needed the same by hand (workshop,
# Nov 2026). So install or repair them without the pop-up, the way Homebrew's
# own installer does: ask Software Update for the package and install it with
# softwareupdate. The pop-up is only the fallback.
CLT_DIR=/Library/Developer/CommandLineTools

# True when the tools work: the selected developer folder has git, and Apple's
# git runs (which also fails when a full Xcode's licence was never accepted).
# /usr/bin/git only shows Apple's pop-up when no tools are selected at all,
# and that case returns before it runs.
clt_works() {
    local dev
    dev=$(xcode-select -p 2>/dev/null) || return 1
    [ -n "$dev" ] && [ -x "$dev/usr/bin/git" ] || return 1
    /usr/bin/git --version >/dev/null 2>&1
}

# Tell Claude (through the status file) that a long, quiet part has started,
# so Claude can tell the student in the chat - that is where the student is
# looking, not at this window.
#   line 1:  long-wait      (while it runs)   then   running
#   later:   what: ... / how-long: ...        then   long-wait: finished | not-finished
LONG_WAIT_OPEN=0
note_long_wait() {      # $1 = what is being installed, $2 = how long it usually takes
    [ -n "$STATUS_FILE" ] || return 0
    LONG_WAIT_OPEN=1
    printf 'long-wait\nwhat: %s\nhow-long: %s\nThe setup is installing this inside its own window. No pop-up will appear and the student does not need to do anything.\n' \
        "$1" "$2" > "$STATUS_FILE" 2>/dev/null || true
}
note_long_wait_end() {  # $1 = finished | not-finished
    [ "$LONG_WAIT_OPEN" -eq 1 ] || return 0
    LONG_WAIT_OPEN=0
    [ -n "$STATUS_FILE" ] || return 0
    printf 'running\nlong-wait: %s\n' "$1" > "$STATUS_FILE" 2>/dev/null || true
}

# Ask Software Update for the newest Command Line Tools and install them.
install_clt_quietly() {
    # This placeholder file makes softwareupdate list the Command Line Tools.
    local placeholder=/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress label
    info "Type your Mac password if asked (nothing shows while you type)."
    sudo /usr/bin/touch "$placeholder" || return 1
    # Only now, with the password typed: from here on nothing is asked.
    note_long_wait "Apple's command line tools" "5-15 minutes"
    info "Looking up Apple's command line tools in Software Update (about a minute)..."
    info "No pop-up appears for this. It installs here, in this window."
    # The lookup can hang for a long time on a weak connection, with nothing on
    # screen (students saw a frozen window, Dec 2026). Run it with a limit of
    # 5 minutes and say every minute that it is still looking. If it runs out
    # of time, the caller opens Apple's own installer box instead.
    local list_file list_pid waited=0
    list_file=$(mktemp /tmp/vca-clt-list.XXXXXX)
    /usr/sbin/softwareupdate -l >"$list_file" 2>/dev/null &
    list_pid=$!
    while kill -0 "$list_pid" 2>/dev/null; do
        sleep 5; waited=$((waited + 5))
        if [ "$waited" -ge 300 ]; then
            kill "$list_pid" 2>/dev/null
            warn "Software Update did not answer within 5 minutes."
            break
        fi
        [ $((waited % 60)) -ne 0 ] || info "Still looking - $((waited / 60)) min so far. This is normal."
    done
    wait "$list_pid" 2>/dev/null
    label=$(cat "$list_file" 2>/dev/null |
        grep -B 1 -E 'Command Line Tools' |
        awk -F'*' '/^ *\*/ {print $2}' |
        sed -e 's/^ *Label: //' -e 's/^ *//' |
        sort -V | tail -n 1)
    rm -f "$list_file"
    if [ -z "$label" ]; then
        sudo /bin/rm -f "$placeholder"
        warn "Software Update didn't offer the command line tools."
        return 1
    fi
    info "Installing \"$label\" - about 1 GB, usually 5-15 minutes. Please wait..."
    info "Apple shows no progress bar for this, so a line appears here every minute."
    # Apple's installer prints next to nothing while it downloads, so the
    # window looked frozen and students closed it (Dec 2026). Say so every
    # minute. The install itself stays in the foreground, unchanged.
    local started hb rc
    started=$(date +%s)
    # The loop's own "sleep" must die with it: left behind, it keeps this
    # window's log open for up to a minute after the script has finished, and
    # the end of the log is lost if the window closes first (cloud test, Dec 2026).
    ( nap=""
      trap '[ -z "$nap" ] || kill "$nap" 2>/dev/null; exit 0' TERM
      while :; do
          sleep 60 & nap=$!
          wait "$nap"
          info "Still installing Apple's command line tools - $(( ($(date +%s) - started) / 60 )) min so far. This is normal, please keep waiting."
      done ) &
    hb=$!
    sudo /usr/sbin/softwareupdate -i "$label"; rc=$?
    kill "$hb" 2>/dev/null; wait "$hb" 2>/dev/null
    if [ "$rc" -ne 0 ]; then
        sudo /bin/rm -f "$placeholder"
        return 1
    fi
    sudo /bin/rm -f "$placeholder"
    sudo /usr/bin/xcode-select --switch "$CLT_DIR" || true
    clt_works
}

step "Checking Apple's command line tools (not the full Xcode app)"
if clt_works; then
    ok "Apple's command line tools work: $(xcode-select -p)"
elif [ "$DIAGNOSE_ONLY" -eq 1 ]; then
    warn "Apple's command line tools are missing or broken. Would install them (not the full Xcode app)."
else
    clt_dev=$(xcode-select -p 2>/dev/null || true)
    if [ -n "$clt_dev" ]; then
        warn "Apple's command line tools at $clt_dev don't work (common after a macOS update)."
    else
        warn "Apple's command line tools are missing."
    fi
    info "Installing them now - this is NOT the full Xcode app."
    # Working tools next to a full Xcode that doesn't run (e.g. its licence was
    # never accepted): just use the tools.
    if [ "$clt_dev" != "$CLT_DIR" ] && [ -x "$CLT_DIR/usr/bin/git" ] &&
       "$CLT_DIR/usr/bin/git" --version >/dev/null 2>&1; then
        sudo /usr/bin/xcode-select --switch "$CLT_DIR" || true
    fi
    if clt_works || install_clt_quietly; then
        note_long_wait_end finished
        ok "Apple's command line tools work: $(xcode-select -p)"
    else
        note_long_wait_end not-finished
        # Fallback: Apple's own pop-up. Wait for it here, so nobody has to
        # start the script again.
        warn "Couldn't install them automatically - opening Apple's installer instead."
        say "  In the box that appears, click 'Install' - NOT 'Get Xcode' - then 'Agree'." "$C_YELLOW"
        say "  Can't see the box? It may be hiding behind this window: look for a new" "$C_YELLOW"
        say "  icon in the Dock (bottom of the screen) and click it." "$C_YELLOW"
        # A note for Claude: the student has something to click now.
        [ -z "$STATUS_FILE" ] || printf 'apple-tools\nApple is showing a box to install its Command Line Tools. The student clicks Install (not Get Xcode), then Agree.\n' > "$STATUS_FILE" 2>/dev/null || true
        xcode-select --install >/dev/null 2>&1 || true
        # Apple's box likes to open behind other windows. Bring it forward.
        ( sleep 3; /usr/bin/osascript -e 'tell application "Install Command Line Developer Tools" to activate' ) >/dev/null 2>&1 &
        if [ -t 0 ]; then
            # Carry on by itself as soon as the tools work - nobody has to come
            # back and press a key (students didn't know to, Dec 2026). Give it
            # up to 45 minutes, and say every minute that it is still waiting.
            info "This window carries on by itself when Apple's installer has finished."
            clt_wait=0; clt_good=0
            while [ "$clt_wait" -lt 270 ]; do
                sleep 10; clt_wait=$((clt_wait + 1))
                if [ -x "$CLT_DIR/usr/bin/git" ] && "$CLT_DIR/usr/bin/git" --version >/dev/null 2>&1 &&
                   ! pgrep -f "Install Command Line Developer Tools" >/dev/null 2>&1; then
                    # Seen working twice in a row, so the installer is really done.
                    clt_good=$((clt_good + 1))
                    [ "$clt_good" -ge 2 ] && break
                else
                    clt_good=0
                fi
                [ $((clt_wait % 6)) -ne 0 ] || info "Waiting for Apple's installer - $((clt_wait / 6)) min so far..."
            done
            clt_works || sudo /usr/bin/xcode-select --switch "$CLT_DIR" 2>/dev/null || true
        fi
        [ -z "$STATUS_FILE" ] || printf 'running\n' > "$STATUS_FILE" 2>/dev/null || true
        if clt_works; then
            ok "Apple's command line tools work: $(xcode-select -p)"
        else
            fail "Apple's command line tools still aren't working."
            say "  When Apple's installer finishes, run the same setup line again." "$C_YELLOW"
            exit 2
        fi
    fi
fi

# ---------- Preflight: Homebrew ----------
step "Checking Homebrew (the macOS package manager)"

# brew might be installed but not on PATH yet (especially on Apple Silicon).
# Probe both standard prefixes before declaring it missing.
BREW_BIN=""
if command -v brew >/dev/null 2>&1; then
    BREW_BIN="$(command -v brew)"
elif [ -x /opt/homebrew/bin/brew ]; then
    BREW_BIN="/opt/homebrew/bin/brew"
elif [ -x /usr/local/bin/brew ]; then
    BREW_BIN="/usr/local/bin/brew"
fi

if [ "$INSTALL_ROUTE" = direct ]; then
    # Never used to install anything on this Mac (see "Checking this Mac").
    info "Skipping Homebrew - missing tools will be downloaded directly instead."
elif [ -n "$BREW_BIN" ]; then
    # Make sure this shell can find brew and everything it installs.
    command -v brew >/dev/null 2>&1 || eval "$("$BREW_BIN" shellenv)"
    ok "Homebrew: $($BREW_BIN --version | head -n 1)  ($BREW_BIN)"
else
    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        fail "Homebrew not found. Re-run without --diagnose-only to install it."
        exit 2
    fi
    info "Installing Homebrew (this may take a few minutes)..."
    info "Type your Mac password if asked (nothing shows while you type)."
    # Ask for the password here, once. With it in hand Homebrew's installer can
    # run without stopping at its own "Press RETURN/ENTER to continue" question,
    # which a student would not know to answer.
    brew_installer="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    brew_keep_pid=""
    if sudo -v; then
        # Keep the password fresh while the download runs, so it is not asked twice.
        ( while sudo -n -v 2>/dev/null && kill -0 $$ 2>/dev/null; do sleep 50; done ) >/dev/null 2>&1 &
        brew_keep_pid=$!
        NONINTERACTIVE=1 /bin/bash -c "$brew_installer"
    else
        # No password given (or this account cannot use one): let Homebrew ask in its own way.
        /bin/bash -c "$brew_installer"
    fi
    brew_rc=$?
    [ -n "$brew_keep_pid" ] && kill "$brew_keep_pid" 2>/dev/null
    if [ "$brew_rc" -ne 0 ] || [ -z "$brew_installer" ]; then
        fail "Homebrew install failed. Visit https://brew.sh for manual instructions."
        exit 2
    fi
    if [ -x /opt/homebrew/bin/brew ]; then
        BREW_BIN="/opt/homebrew/bin/brew"
    elif [ -x /usr/local/bin/brew ]; then
        BREW_BIN="/usr/local/bin/brew"
    else
        fail "Homebrew install completed but 'brew' not found in /opt/homebrew or /usr/local."
        exit 2
    fi
    eval "$("$BREW_BIN" shellenv)"
    ok "Homebrew installed: $BREW_BIN"

    # Persist the brew shellenv line in the user's rc so future shells see it
    BREW_ENV_LINE="eval \"\$($BREW_BIN shellenv)\""
    if ! grep -qsF "$BREW_ENV_LINE" "$RC_FILE"; then
        {
            echo ""
            echo "# Homebrew (added by fix-vibecode-mac.sh on $(date '+%Y-%m-%d %H:%M:%S'))"
            echo "$BREW_ENV_LINE"
        } >> "$RC_FILE"
        ok "Wrote brew shellenv to $RC_FILE"
    fi
fi

# ---------- Back up shell rc files ----------
step "Backing up your shell config"
BACKUP_DIR="$HOME/dotfile-backups"
if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
    info "Diagnose only - nothing will be changed, so no backup needed."
else
    mkdir -p "$BACKUP_DIR"
    # ~/.npmrc too: the script may point npm at ~/.npm-global (see below).
    for f in "$HOME/.zshrc" "$HOME/.bash_profile" "$HOME/.profile" "$HOME/.bashrc" "$HOME/.npmrc"; do
        if [ -f "$f" ]; then
            cp "$f" "$BACKUP_DIR/$(basename "$f").$STAMP.bak"
            info "Backed up: $f -> $BACKUP_DIR/$(basename "$f").$STAMP.bak"
        fi
    done
    ok "Backups in $BACKUP_DIR"
fi

# ---------- Wrapper around brew install ----------
brew_install() {
    # brew_install <formula>
    local formula="$1"
    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        warn "WOULD: brew install $formula"
        return 1
    fi
    "$BREW_BIN" install "$formula"
}

# ---------- Python ----------
step "Checking Python"

find_python_candidates() {
    # Print one path per line. Use unique to dedupe.
    {
        # brew formulas
        for p in /opt/homebrew/bin/python3 /opt/homebrew/bin/python3.15 /opt/homebrew/bin/python3.14 /opt/homebrew/bin/python3.13 \
                 /usr/local/bin/python3 /usr/local/bin/python3.15 /usr/local/bin/python3.14 /usr/local/bin/python3.13; do
            [ -x "$p" ] && echo "$p"
        done
        # Apple's preinstalled (we'll filter out by version anyway)
        [ -x /usr/bin/python3 ] && echo /usr/bin/python3
        # python.org installer (Frameworks)
        for d in /Library/Frameworks/Python.framework/Versions/3.15/bin \
                 /Library/Frameworks/Python.framework/Versions/3.14/bin \
                 /Library/Frameworks/Python.framework/Versions/3.13/bin; do
            [ -x "$d/python3" ] && echo "$d/python3"
        done
        # pyenv shims and Anaconda/Miniconda
        [ -x "$HOME/.pyenv/shims/python3" ] && echo "$HOME/.pyenv/shims/python3"
        for c in "$HOME/anaconda3/bin/python3" "$HOME/miniconda3/bin/python3" "$HOME/miniforge3/bin/python3"; do
            [ -x "$c" ] && echo "$c"
        done
    } | awk '!seen[$0]++'
}

python_cmd_dir() {
    # python_cmd_dir <python exe> <version>
    # Folder to put first on PATH so plain `python3` runs this Python.
    # Since Oct 2026 Homebrew's default Python is 3.15, so a fresh python@3.14
    # only creates `python3.14` in /opt/homebrew/bin; its plain `python3` (and
    # `python`, `pip`) live in <brew prefix>/opt/python@3.14/libexec/bin.
    # Older python@3.14 installs (from when it was the default) still have
    # plain python3 next to the exe, so the exe's own folder is right for them.
    local exe="$1" ver="$2" mm prefix libexec_bin
    mm=$(echo "$ver" | cut -d. -f1-2)
    if [ -n "$BREW_BIN" ]; then
        prefix=$("$BREW_BIN" --prefix 2>/dev/null)
        libexec_bin="$prefix/opt/python@$mm/libexec/bin"
        case "$exe" in
            "$prefix"/*)
                if [ -x "$libexec_bin/python3" ]; then
                    echo "$libexec_bin"
                    return
                fi
                ;;
        esac
    fi
    dirname "$exe"
}

use_python() {
    # use_python <python exe> <version> <status>
    # Put this Python first on PATH (now and in new windows), then prove that
    # typing plain `python3` really runs it - not Apple's old built-in 3.9.
    local exe="$1" ver="$2" status="$3" dir now
    dir=$(python_cmd_dir "$exe" "$ver")
    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        # Report what typing python3 does RIGHT NOW (nothing gets changed).
        now=$(tool_version python3)
        ensure_path_line_in_rc "$dir" || true
        if [ -n "$now" ] && ver_ge "$now" "3.14.0"; then
            set_result python "$status" "$ver" "$exe"
        else
            warn "Typing python3 currently runs ${now:-nothing}, not Python $ver."
            set_result python Skipped "$ver" "$exe" "python3 runs ${now:-nothing} - would fix PATH"
        fi
        return
    fi
    ensure_path_line_in_rc "$dir" || true
    hash -r
    now=$(tool_version python3)
    if [ -z "$now" ] || ! ver_ge "$now" "3.14.0"; then
        # An older python3 is still found first - move our folder to the front.
        ensure_path_line_in_rc "$dir" first || true
        hash -r
        now=$(tool_version python3)
    fi
    if [ -n "$now" ] && ver_ge "$now" "3.14.0"; then
        ok "Typing python3 runs Python $now"
        set_result python "$status" "$ver" "$exe"
    else
        fail "Typing python3 runs ${now:-nothing} instead of Python $ver."
        set_result python Failed "$ver" "$exe" "python3 runs ${now:-nothing}, not $ver"
    fi
}

install_python() {
    local best_path="" best_ver=""
    while IFS= read -r p; do
        [ -z "$p" ] && continue
        local v
        v=$(tool_version "$p")
        [ -z "$v" ] && continue
        if [ -z "$best_ver" ] || ver_ge "$v" "$best_ver"; then
            best_ver="$v"; best_path="$p"
        fi
    done < <(find_python_candidates)

    if [ -n "$best_path" ] && ver_ge "$best_ver" "3.14.0"; then
        ok "Python $best_ver: $best_path"
        use_python "$best_path" "$best_ver" AlreadyInstalled
        return
    fi

    if [ -n "$best_path" ]; then
        warn "Found Python $best_ver, but workshop requires 3.14+. Will install Python 3.14."
    else
        warn "No suitable Python found."
    fi

    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        if [ "$INSTALL_ROUTE" = direct ]; then
            set_result python Skipped "" "" "Would install Python 3.14 from python.org"
        else
            set_result python Skipped "" "" "Would install python@3.14 via brew"
        fi
        return
    fi

    if [ "$INSTALL_ROUTE" = direct ]; then
        local dnewp="" dv="" dp
        if direct_install_python; then
            hash -r
            for dp in /Library/Frameworks/Python.framework/Versions/3.14/bin/python3.14 /usr/local/bin/python3.14; do
                if [ -x "$dp" ]; then
                    dv=$(tool_version "$dp")
                    if [ -n "$dv" ] && ver_ge "$dv" "3.14.0"; then dnewp="$dp"; break; fi
                fi
            done
            if [ -n "$dnewp" ]; then
                ok "Python $dv installed: $dnewp"
                use_python "$dnewp" "$dv" Installed
            else
                fail "The Python installer finished, but Python 3.14 wasn't found."
                set_result python Failed "" "" "Post-install search failed"
            fi
        else
            set_result python Failed "" "" "Python download/install failed - check the internet, then re-run"
        fi
        return
    fi

    info "Installing python@3.14 via brew..."
    if "$BREW_BIN" install python@3.14; then
        hash -r
        # brew links it as /opt/homebrew/bin/python3.14 (or /usr/local on Intel)
        local newp="" v=""
        for p in /opt/homebrew/bin/python3.14 /usr/local/bin/python3.14 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
            if [ -x "$p" ]; then
                v=$(tool_version "$p")
                if [ -n "$v" ] && ver_ge "$v" "3.14.0"; then
                    newp="$p"; break
                fi
            fi
        done
        if [ -n "$newp" ]; then
            ok "Python $v installed: $newp"
            use_python "$newp" "$v" Installed
        else
            fail "Python install succeeded but python3.14 not found."
            set_result python Failed "" "" "Post-install search failed"
        fi
    else
        fail "brew install python@3.14 failed (exit $?)"
        set_result python Failed "" "" "brew install failed"
    fi
}

install_python

# ---------- Node.js ----------
step "Checking Node.js"

# Oldest Node the workshop tools support: Vercel CLI needs 20+, Claude Code asks
# for 22+. 23 and 25 were short-lived releases that no longer get security
# fixes. Raise NODE_MIN_MAJOR to 24 after April 2027 (Node 22's end of life).
NODE_MIN_MAJOR=22
node_too_old() {
    # node_too_old <major version number>
    [ "$1" -lt "$NODE_MIN_MAJOR" ] || [ "$1" -eq 23 ] || [ "$1" -eq 25 ]
}

install_node() {
    if command -v node >/dev/null 2>&1; then
        local nv npmv node_src
        nv=$(tool_version node)
        npmv=$(tool_version npm)
        node_src=$(command -v node)
        ok "node ${nv:-(no version)},  npm ${npmv:-(no version)}  ($node_src)"

        if node_too_old "$(major_of "$nv")"; then
            warn "Node ${nv:-(broken)} is too old or out of support (need v$NODE_MIN_MAJOR+, not 23/25)."
            if [ "$DIAGNOSE_ONLY" -eq 0 ]; then
                if [ "$INSTALL_ROUTE" = direct ]; then
                    info "Upgrading: downloading Node.js $NODE_LTS_MAJOR from nodejs.org..."
                    direct_install_node || true
                else
                    info "Upgrading Node via brew..."
                    # `brew install` won't upgrade a Node that brew already manages.
                    if "$BREW_BIN" list --versions node >/dev/null 2>&1; then
                        "$BREW_BIN" upgrade node || true
                    else
                        "$BREW_BIN" install node || true
                    fi
                fi
                hash -r
                local nv2 node2_src
                nv2=$(tool_version node)
                node2_src=$(command -v node 2>/dev/null || true)
                if [ -n "$nv2" ] && ! node_too_old "$(major_of "$nv2")"; then
                    ok "node upgraded: $nv2"
                    set_result node Installed "$nv2" "$node2_src"
                else
                    fail "Node is still ${nv2:-not working} after the upgrade ($node2_src)."
                    info "Another Node install (e.g. from nodejs.org or nvm) is probably found first."
                    set_result node Failed "$nv2" "$node2_src" "Still ${nv2:-not working} - remove the older Node, then re-run"
                fi
            else
                set_result node Skipped "$nv" "$node_src" "Would upgrade to the current LTS"
            fi
        else
            set_result node AlreadyInstalled "$nv" "$node_src"
        fi
        return
    fi

    warn "node not on PATH."
    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        if [ "$INSTALL_ROUTE" = direct ]; then
            set_result node Skipped "" "" "Would download Node.js $NODE_LTS_MAJOR from nodejs.org"
        else
            set_result node Skipped "" "" "Would install node via brew"
        fi
        return
    fi

    if [ "$INSTALL_ROUTE" = direct ]; then
        local dnv
        if direct_install_node; then
            dnv=$(tool_version node)
            if [ -n "$dnv" ]; then
                ok "Node $dnv installed: $(command -v node)"
                set_result node Installed "$dnv" "$(command -v node)"
            else
                fail "Node.js downloaded, but it doesn't run."
                set_result node Failed "" "$(command -v node 2>/dev/null || true)" "Downloaded, but node --version fails"
            fi
        else
            set_result node Failed "" "" "Node.js download failed - check the internet, then re-run"
        fi
        return
    fi

    info "Installing Node.js via brew..."
    if "$BREW_BIN" install node; then
        hash -r
        local nv
        nv=$(tool_version node)
        if [ -n "$nv" ]; then
            ok "Node $nv installed: $(command -v node)"
            set_result node Installed "$nv" "$(command -v node)"
        else
            fail "brew installed node, but it doesn't run."
            set_result node Failed "" "$(command -v node 2>/dev/null || true)" "Installed, but node --version fails"
        fi
    else
        fail "brew install node failed."
        set_result node Failed "" "" "brew install failed"
    fi
}

install_node

# ---------- Git ----------
step "Checking Git"

install_git() {
    if command -v git >/dev/null 2>&1; then
        local gv git_src
        gv=$(tool_version git)
        git_src=$(command -v git)
        if [ -z "$gv" ]; then
            # Typical after a macOS upgrade: Apple's git can't find its developer
            # tools and prints an "xcrun: error" instead of a version.
            fail "git is there ($git_src) but doesn't run - Apple's command line tools need repairing."
            info "Fix: run this setup again - it repairs them. If it still fails, ask a workshop assistant."
            set_result git Failed "" "$git_src" "git doesn't run - run the setup again (it repairs Apple's tools)"
            return
        fi
        ok "git $gv  ($git_src)"
        set_result git AlreadyInstalled "$gv" "$git_src"
    else
        if [ "$INSTALL_ROUTE" = direct ]; then
            # On this route git comes from Apple's developer tools (checked above).
            fail "git not found - it comes with Apple's command line tools."
            info "Fix: run this setup again - it installs them. If it still fails, ask a workshop assistant."
            set_result git Failed "" "" "Run the setup again (it installs Apple's tools)"
            return
        fi
        if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
            warn "git not found. Would install via brew."
            set_result git Skipped "" "" "Would install git via brew"
            return
        fi
        info "Installing Git via brew..."
        if "$BREW_BIN" install git; then
            hash -r
            local gv
            gv=$(tool_version git)
            if [ -z "$gv" ]; then
                fail "brew installed git, but it doesn't run."
                set_result git Failed "" "$(command -v git 2>/dev/null || true)" "Installed, but git --version fails"
                return
            fi
            ok "Git installed: $gv"
            set_result git Installed "$gv" "$(command -v git)"
        else
            fail "brew install git failed."
            set_result git Failed "" "" "brew install failed"
            return
        fi
    fi

    # Surface git identity status — don't prompt; students may not have a GitHub yet
    if [ "$DIAGNOSE_ONLY" -eq 0 ]; then
        local existing_name existing_email
        existing_name=$(git config --global user.name 2>/dev/null || true)
        existing_email=$(git config --global user.email 2>/dev/null || true)
        if [ -z "$existing_name" ] || [ -z "$existing_email" ]; then
            warn "git user.name / user.email not set - configure before your first commit (see end of run)."
        else
            ok "git user.name = $existing_name"
            ok "git user.email = $existing_email"
        fi
    fi
}

install_git

# ---------- GitHub CLI ----------
step "Checking GitHub CLI (gh)"

install_gh() {
    if command -v gh >/dev/null 2>&1; then
        local ghv gh_src
        ghv=$(tool_version gh)
        gh_src=$(command -v gh)
        if [ -n "$ghv" ]; then
            ok "gh $ghv  ($gh_src)"
            set_result gh AlreadyInstalled "$ghv" "$gh_src"
        else
            fail "gh is there ($gh_src) but doesn't run."
            set_result gh Failed "" "$gh_src" "gh doesn't run - reinstall GitHub CLI, then re-run"
        fi
        return
    fi
    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        if [ "$INSTALL_ROUTE" = direct ]; then
            warn "gh not found. Would download it from GitHub."
            set_result gh Skipped "" "" "Would download GitHub CLI from GitHub"
        else
            warn "gh not found. Would install via brew."
            set_result gh Skipped "" "" "Would install gh via brew"
        fi
        return
    fi
    if [ "$INSTALL_ROUTE" = direct ]; then
        local dghv
        if direct_install_gh; then
            dghv=$(tool_version gh)
            if [ -n "$dghv" ]; then
                ok "GitHub CLI installed: $dghv"
                set_result gh Installed "$dghv" "$(command -v gh)"
            else
                fail "GitHub CLI downloaded, but it doesn't run."
                set_result gh Failed "" "$(command -v gh 2>/dev/null || true)" "Downloaded, but gh --version fails"
            fi
        else
            set_result gh Failed "" "" "GitHub CLI download failed - check the internet, then re-run"
        fi
        return
    fi
    info "Installing GitHub CLI via brew..."
    if "$BREW_BIN" install gh; then
        hash -r
        local ghv
        ghv=$(tool_version gh)
        if [ -n "$ghv" ]; then
            ok "GitHub CLI installed: $ghv"
            set_result gh Installed "$ghv" "$(command -v gh)"
        else
            fail "brew installed gh, but it doesn't run."
            set_result gh Failed "" "$(command -v gh 2>/dev/null || true)" "Installed, but gh --version fails"
        fi
    else
        fail "brew install gh failed."
        set_result gh Failed "" "" "brew install failed"
    fi
}

install_gh

# ---------- Supabase CLI ----------
step "Checking Supabase CLI"

# Every Mac gets Supabase's own download from GitHub - the same file Supabase's
# Homebrew recipe fetches - never "brew install supabase/tap/supabase". That
# recipe has no ready-made Homebrew package, so Homebrew first checks Apple's
# developer tools and stops with an Xcode / Command Line Tools error on Macs
# where they are missing or older than macOS, which is common right after a
# macOS update (workshop, Nov 2026). Supabase itself needs neither.
install_supabase() {
    local sbv sb_src was_broken=0
    if command -v supabase >/dev/null 2>&1; then
        sbv=$(tool_version supabase)
        sb_src=$(command -v supabase)
        if [ -n "$sbv" ]; then
            ok "supabase $sbv  ($sb_src)"
            set_result supabase AlreadyInstalled "$sbv" "$sb_src"
            return
        fi
        fail "supabase is there ($sb_src) but doesn't run."
        if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
            set_result supabase Failed "" "$sb_src" "Doesn't run - a full run downloads a fresh copy"
            return
        fi
        # A broken copy from an older Homebrew install would stay first on PATH
        # in new windows, so take it away first.
        if [ -n "${BREW_BIN:-}" ] && "$BREW_BIN" list --formula supabase >/dev/null 2>&1; then
            info "Removing Homebrew's broken copy of Supabase CLI..."
            "$BREW_BIN" uninstall supabase || true
        fi
        info "Downloading a fresh copy from Supabase..."
        was_broken=1
    elif [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        warn "supabase not found. Would download it from Supabase (GitHub)."
        set_result supabase Skipped "" "" "Would download Supabase CLI from GitHub"
        return
    fi
    if direct_install_supabase; then
        if [ "$was_broken" -eq 1 ]; then
            # Put the fresh copy ahead of any other broken one.
            ensure_path_line_in_rc "$LOCAL_BIN" first || true
            hash -r
        fi
        sbv=$(tool_version supabase)
        if [ -n "$sbv" ]; then
            ok "Supabase CLI installed: $sbv"
            set_result supabase Installed "$sbv" "$(command -v supabase)"
        else
            fail "Supabase CLI downloaded, but it doesn't run."
            set_result supabase Failed "" "$(command -v supabase 2>/dev/null || true)" "Downloaded, but supabase --version fails"
        fi
    else
        set_result supabase Failed "" "" "Supabase CLI download failed - check the internet, then re-run"
    fi
}

install_supabase

# ---------- Vercel CLI ----------
step "Checking Vercel CLI"

install_vercel() {
    if command -v vercel >/dev/null 2>&1; then
        local vcv vc_src
        vcv=$(tool_version vercel)
        vc_src=$(command -v vercel)
        if [ -n "$vcv" ]; then
            ok "vercel $vcv  ($vc_src)"
            set_result vercel AlreadyInstalled "$vcv" "$vc_src"
        else
            fail "vercel is there ($vc_src) but doesn't run."
            set_result vercel Failed "" "$vc_src" "vercel doesn't run - reinstall it (npm install -g vercel), then re-run"
        fi
        return
    fi
    if ! command -v npm >/dev/null 2>&1; then
        if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
            warn "vercel not found. Would install via npm once Node is installed."
            set_result vercel Skipped "" "" "Would install via npm (after Node)"
        else
            warn "npm not available - cannot install Vercel CLI."
            set_result vercel Failed "" "" "npm not available"
        fi
        return
    fi
    if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        ensure_npm_global_writable
        warn "vercel not found. Would install via npm."
        set_result vercel Skipped "" "" "Would install vercel via npm"
        return
    fi
    ensure_npm_global_writable
    info "Installing Vercel CLI via npm install -g vercel..."
    if npm install -g vercel; then
        hash -r
        local vcv
        if ! command -v vercel >/dev/null 2>&1; then
            fail "npm reported success but 'vercel' not on PATH."
            set_result vercel Failed "" "" "Post-install search failed"
        else
            vcv=$(tool_version vercel)
            if [ -n "$vcv" ]; then
                ok "Vercel CLI installed: $vcv"
                set_result vercel Installed "$vcv" "$(command -v vercel)"
            else
                fail "npm installed vercel, but it doesn't run."
                set_result vercel Failed "" "$(command -v vercel)" "Installed, but vercel --version fails"
            fi
        fi
    else
        fail "npm install -g vercel failed."
        set_result vercel Failed "" "" "npm install failed"
    fi
}

install_vercel

# ---------- Claude Code ----------
if [ "$SKIP_CLAUDE_CODE" -eq 0 ] && [ "$DIAGNOSE_ONLY" -eq 0 ]; then
    step "Installing Claude Code"
    # Installed earlier by Anthropic's installer but never added to PATH?
    if ! command -v claude >/dev/null 2>&1 && [ -x "$HOME/.local/bin/claude" ]; then
        ensure_path_line_in_rc "$HOME/.local/bin" || true
        hash -r
    fi
    cl_src=""; cv=""
    if command -v claude >/dev/null 2>&1; then
        cl_src=$(command -v claude)
        cv=$(tool_version claude)
    fi
    if [ -n "$cv" ]; then
        ok "Claude Code already installed: $cv  ($cl_src)"
        set_result claude AlreadyInstalled "$cv" "$cl_src"
    else
        if [ -n "$cl_src" ]; then
            warn "claude is there ($cl_src) but doesn't start - reinstalling it."
            # A broken npm copy (npm 12+ skips its setup step) would keep being
            # found first, so remove it before installing the real one.
            if is_npm_claude "$cl_src" && command -v npm >/dev/null 2>&1; then
                info "Removing the broken npm copy of Claude Code..."
                npm uninstall -g "@anthropic-ai/claude-code" || true
                hash -r
            fi
        fi
        info "Installing Claude Code with Anthropic's installer (https://claude.ai/install.sh)..."
        if install_claude_native; then
            cv=$(tool_version claude)
            if [ -z "$cv" ] && [ -x "$HOME/.local/bin/claude" ]; then
                # Something older is still found first - put ~/.local/bin in front.
                ensure_path_line_in_rc "$HOME/.local/bin" first || true
                hash -r
                cv=$(tool_version claude)
            fi
            if [ -n "$cv" ]; then
                ok "Claude Code installed: $cv  ($(command -v claude))"
                set_result claude Installed "$cv" "$(command -v claude)"
            else
                fail "Claude Code installed, but it doesn't start."
                set_result claude Failed "" "$(command -v claude 2>/dev/null || true)" "Installed, but claude --version fails - ask an assistant"
            fi
        else
            fail "Anthropic's Claude Code installer failed (no internet, or Claude isn't available in this region)."
            info "Check the internet connection, then re-run. Details: https://code.claude.com/docs/en/setup"
            set_result claude Failed "" "" "Installer failed - check the internet, then re-run"
        fi
    fi
fi

if ! has_result claude; then
    if [ "$SKIP_CLAUDE_CODE" -eq 1 ]; then
        set_result claude Skipped "" "" "Skipped via --skip-claude-code flag"
    elif [ "$DIAGNOSE_ONLY" -eq 1 ]; then
        if command -v claude >/dev/null 2>&1; then
            cv=$(tool_version claude)
            if [ -n "$cv" ]; then
                set_result claude AlreadyInstalled "$cv" "$(command -v claude)"
            else
                set_result claude Failed "" "$(command -v claude)" "claude doesn't start - a normal run reinstalls it"
            fi
        else
            set_result claude Skipped "" "" "Would install with Anthropic's installer"
        fi
    fi
fi

# ---------- Final verification (re-check every tool with --version) ----------
step "Final verification"
hash -r

reverify=(python3 node npm git gh supabase vercel)
[ "$SKIP_CLAUDE_CODE" -eq 0 ] && reverify+=(claude)

for tool in "${reverify[@]}"; do
    # Map python3 -> python in results
    key="$tool"
    [ "$tool" = "python3" ] && key="python"
    if command -v "$tool" >/dev/null 2>&1; then
        v=$(tool_version "$tool")
        if ! has_result "$key"; then
            if [ -n "$v" ]; then
                set_result "$key" AlreadyInstalled "$v" "$(command -v "$tool")"
            else
                set_result "$key" Failed "" "$(command -v "$tool")" "Found, but didn't report a version (broken install?)"
            fi
        fi
    else
        if ! has_result "$key"; then
            if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
                set_result "$key" Skipped "" "" "Not installed yet"
            else
                set_result "$key" Failed "" "" "Not on PATH in this shell"
            fi
        fi
    fi
done

# ---------- Render the final table ----------
echo ""
say "  Tool        Status              Version                 Path" "$C_CYAN"
say "  ----------- ------------------- ----------------------- --------------------------------------------------" "$C_CYAN"
all_good=1
i=0
while [ $i -lt ${#RES_TOOLS[@]} ]; do
    t="${RES_TOOLS[$i]}"
    s="${RES_STATUS[$i]}"
    v="${RES_VERSION[$i]}"
    p="${RES_PATH[$i]}"
    n="${RES_NOTES[$i]}"
    case "$s" in
        Installed|AlreadyInstalled|PathFixed) color="$C_GREEN" ;;
        Skipped)                              color="$C_YELLOW" ;;
        Failed)                               color="$C_RED"; all_good=0 ;;
        *)                                    color="$C_GRAY" ;;
    esac
    printf '%s  %-11s %-19s %-23s %s%s\n' "$color" "$t" "$s" "$v" "$p" "$C_RESET"
    if [ -n "$n" ]; then
        printf '%s              note: %s%s\n' "$C_GRAY" "$n" "$C_RESET"
    fi
    i=$((i + 1))
done

echo ""
if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
    say "  Diagnose-only finished. Re-run WITHOUT --diagnose-only to apply fixes." "$C_YELLOW"
elif [ "$all_good" -eq 1 ]; then
    say "  All tools are working in THIS shell." "$C_GREEN"
else
    say "  Some tools failed. See the table above." "$C_YELLOW"
fi

# Is this tool's row in the table a good one?
tool_ok() {
    local tool="$1" i=0
    while [ $i -lt ${#RES_TOOLS[@]} ]; do
        if [ "${RES_TOOLS[$i]}" = "$tool" ]; then
            case "${RES_STATUS[$i]}" in
                Installed|AlreadyInstalled|PathFixed) return 0 ;;
            esac
            return 1
        fi
        i=$((i + 1))
    done
    return 1
}

# ---------- Sign in to GitHub, Supabase and Vercel ----------
# Done here so the student never has to type a command. Each one opens the
# browser. The sign-ins are saved in the student's home folder, where Claude
# finds them afterwards.
SIGNED_gh=0; SIGNED_supabase=0; SIGNED_vercel=0

# Sign-ins need a person at a real Terminal window: not in a cloud test, not
# with --no-sign-in, not when the screen or keyboard is a pipe.
CAN_SIGN_IN=1
if [ "$NO_SIGN_IN" -eq 1 ] || [ "$DIAGNOSE_ONLY" -eq 1 ] || [ "$HAS_TTY" -eq 0 ] \
   || [ -n "${CI:-}" ] || [ -n "${GITHUB_ACTIONS:-}" ] || ! { : >/dev/tty; } 2>/dev/null; then
    CAN_SIGN_IN=0
fi

# Supabase and Vercel refuse their normal browser sign-in when they think an
# AI agent is running them - and a window opened by Claude can carry Claude's
# markers. A person is sitting at this window, so take the markers off.
unset CLAUDECODE CLAUDE_CODE CLAUDE_CODE_ENTRYPOINT AI_AGENT CURSOR_AGENT CURSOR_TRACE_ID

# Input comes from nowhere, so a tool can never stop to ask a question.
signed_in() {
    case "$1" in
        gh)       gh auth status --hostname github.com </dev/null >/dev/null 2>&1 ;;
        supabase) supabase projects list </dev/null >/dev/null 2>&1 ;;
        vercel)   vercel whoami </dev/null >/dev/null 2>&1 ;;
        *)        return 1 ;;
    esac
}

mark_signed_in() {
    case "$1" in
        gh)       SIGNED_gh=1 ;;
        supabase) SIGNED_supabase=1 ;;
        vercel)   SIGNED_vercel=1 ;;
    esac
}

# The real name of this Terminal window, like /dev/ttys003. The short name
# /dev/tty means the same window, but Supabase's sign-in crashes when it is
# handed that one on a Mac ("EINVAL: invalid argument, kqueue").
sign_in_terminal() {
    local t
    t=$(ps -o tty= -p $$ 2>/dev/null | tr -d ' ')
    case "$t" in
        tty*) t="/dev/$t" ;;
        *)    t="" ;;
    esac
    if [ -n "$t" ] && [ -c "$t" ] && { : >"$t"; } 2>/dev/null; then
        printf '%s\n' "$t"
    else
        printf '/dev/tty\n'
    fi
}

# Throw away anything already waiting in the keyboard queue (stray key presses,
# or a late answer from the Terminal app itself), so the sign-in's first
# question does not read it as the student's reply.
flush_keyboard() {
    /usr/bin/perl -MPOSIX -e 'open(my $t, "<", $ARGV[0]) or exit 0; POSIX::tcflush(fileno($t), POSIX::TCIFLUSH);' "$1" 2>/dev/null || true
}

# The status note says which sign-in the window is on, and how the earlier
# ones ended, so Claude can follow along without the student saying "done".
#   line 1:  sign-in github | sign-in supabase | sign-in vercel
#   later:   github: signed-in   (or: not-signed-in)
SIGN_IN_NOTES=""
sign_in_key() {
    case "$1" in gh) echo github ;; *) echo "$1" ;; esac
}
note_sign_in_start() {
    [ -n "$STATUS_FILE" ] || return 0
    printf 'sign-in %s\nThe setup window is waiting for the student to sign in to %s.\n%s' \
        "$(sign_in_key "$1")" "$2" "$SIGN_IN_NOTES" > "$STATUS_FILE" 2>/dev/null || true
}
note_sign_in_end() {
    local state="not-signed-in"
    [ "$2" = "1" ] && state="signed-in"
    SIGN_IN_NOTES="${SIGN_IN_NOTES}$(sign_in_key "$1"): ${state}
"
}

# sign_in <tool> <Name> <number> <login command...>
# The lines telling the student what to do are printed by the caller first.
sign_in() {
    local tool="$1" name="$2" number="$3"
    shift 3
    if ! tool_ok "$tool"; then
        warn "$name is not working yet, so its sign-in is skipped."
        note_sign_in_end "$tool" 0
        return
    fi
    if signed_in "$tool"; then
        ok "Already signed in to $name"
        mark_signed_in "$tool"
        note_sign_in_end "$tool" 1
        return
    fi
    if [ "$CAN_SIGN_IN" -eq 0 ]; then
        warn "Not signed in to $name yet."
        note_sign_in_end "$tool" 0
        return
    fi
    note_sign_in_start "$tool" "$name"
    echo ""
    say "  ----- Sign-in $number of 3: $name -----" "$C_CYAN"
    sign_in_help "$tool"
    echo ""
    # Straight to the real Terminal (not through the log), so the tool can
    # show its questions and read the keyboard.
    local term started
    term=$(sign_in_terminal)
    flush_keyboard "$term"
    started=$(date +%s)
    "$@" <"$term" >"$term" 2>&1 || true
    # A sign-in that gave up within a few seconds never got as far as the
    # browser: it tripped over something at the start (seen with GitHub's
    # first question on a slow Mac). Nothing is lost by asking once more.
    if ! signed_in "$tool" && [ $(( $(date +%s) - started )) -lt 8 ]; then
        info "That stopped before it began. Trying the $name sign-in once more..."
        sleep 2
        flush_keyboard "$term"
        "$@" <"$term" >"$term" 2>&1 || true
    fi
    echo ""
    if signed_in "$tool"; then
        ok "Signed in to $name"
        mark_signed_in "$tool"
        note_sign_in_end "$tool" 1
    else
        note_sign_in_end "$tool" 0
        fail "The $name sign-in did not finish."
        info "No problem - it can be done again later by running this setup once more."
    fi
}

sign_in_help() {
    case "$1" in
        gh)
            say "    1. A code like AB12-CD34 appears below, and a browser page opens." ""
            say "    2. Sign in to GitHub if it asks. Type the code into the page (or paste" ""
            say "       it: it is already copied), click Continue, then Authorize." ""
            say "    3. Come back to this window. It carries on by itself." "" ;;
        supabase)
            say "    1. Press Enter here when it asks. A browser page opens." ""
            say "    2. Choose 'Continue with GitHub' and approve." ""
            say "    3. The page shows a short code. Type it into THIS window, press Enter." "" ;;
        vercel)
            say "    1. A browser page opens (press Enter here if it asks)." ""
            say "    2. Choose 'Continue with GitHub' and approve." ""
            say "    3. If the page shows a code, check it matches the one in this window." "" ;;
    esac
}

# git needs a name and an email before the first save ("commit"). Take them
# from the GitHub account, so the student never types them. The email is
# GitHub's private "noreply" address for that account.
set_git_identity_from_github() {
    tool_ok git || return 0
    local name email login id full
    name=$(git config --global user.name 2>/dev/null || true)
    email=$(git config --global user.email 2>/dev/null || true)
    if [ -n "$name" ] && [ -n "$email" ]; then
        ok "git already knows who you are: $name <$email>"
        return 0
    fi
    login=$(gh api user --jq .login </dev/null 2>/dev/null || true)
    id=$(gh api user --jq .id </dev/null 2>/dev/null || true)
    full=$(gh api user --jq .name </dev/null 2>/dev/null || true)
    case "$id" in ''|*[!0-9]*) id="" ;; esac
    if [ -z "$login" ] || [ -z "$id" ]; then
        warn "Could not read your GitHub profile, so git's name and email are not set yet."
        return 0
    fi
    if [ -z "$name" ]; then
        if [ -z "$full" ] || [ "$full" = "null" ]; then full="$login"; fi
        git config --global user.name "$full"
    fi
    if [ -z "$email" ]; then
        git config --global user.email "${id}+${login}@users.noreply.github.com"
    fi
    ok "git name and email set from your GitHub account ($login)"
}

if [ "$DIAGNOSE_ONLY" -eq 0 ]; then
    step "Signing in to GitHub, Supabase and Vercel"
    if [ "$CAN_SIGN_IN" -eq 1 ]; then
        info "Three sign-ins, one after another. Each one opens your browser."
        info "Use the GitHub account you made for the workshop."
    fi

    gh_login_args=(auth login --hostname github.com --git-protocol https --web)
    if tool_ok gh && gh auth login --help 2>&1 </dev/null | grep -q -- '--clipboard'; then
        gh_login_args+=(--clipboard)
    fi
    # GitHub's own questions ("Y/n", "Press Enter") are switched off: on some
    # Macs the Terminal app answers a behind-the-scenes query at that moment and
    # the question reads it as a wrong reply, which ends the sign-in. With the
    # questions off gh shows the code and waits, but no longer opens the browser
    # itself, so that is done here.
    gh_browser_login() {
        ( sleep 4; open "https://github.com/login/device" >/dev/null 2>&1 ) &
        GH_PROMPT_DISABLED=1 gh "${gh_login_args[@]}"
    }
    sign_in gh GitHub 1 gh_browser_login
    if [ "$SIGNED_gh" -eq 1 ]; then
        # Let git use the GitHub sign-in, so saving to GitHub never asks for a password.
        gh auth setup-git </dev/null >/dev/null 2>&1 || true
        set_git_identity_from_github
    fi
    sign_in supabase Supabase 2 supabase login
    sign_in vercel Vercel 3 vercel login
fi

# ---------- The result list ----------
# The same seven lines every time, so the team can read a picture of it at a
# glance. Students only send it when a line is not OK - the list itself does
# not tell them to send anything.
RESULT_OK=1
result_line() {
    # result_line <number> <label> <ok 0|1> [<note>]
    local mark="✅" note="${4:-}"
    if [ "$3" -ne 1 ]; then
        mark="❌"
        RESULT_OK=0
        [ -n "$note" ] || note="not working"
    fi
    if [ -n "$note" ]; then
        printf ' %s. %-12s %s %s\n' "$1" "$2" "$mark" "$note"
    else
        printf ' %s. %-12s %s\n' "$1" "$2" "$mark"
    fi
}
# result_signin_line <number> <label> <tool> <signed in 0|1>
result_signin_line() {
    if ! tool_ok "$3"; then
        result_line "$1" "$2" 0 "not working"
    elif [ "$4" -eq 1 ]; then
        result_line "$1" "$2" 1 "signed in"
    else
        result_line "$1" "$2" 0 "not signed in"
    fi
}
build_result_list() {
    local bar="==============================" x
    echo "$bar"
    echo " VCA SETUP RESULT"
    echo "$bar"
    echo " Laptop: Mac"
    x=0; tool_ok python && x=1; result_line 1 "Python" "$x"
    x=0; tool_ok node && tool_ok npm && x=1; result_line 2 "Node.js" "$x"
    # Git also needs a name and an email before the first save. The setup takes
    # them from the GitHub account, so without the GitHub sign-in the line says
    # nothing about them (the GitHub line already shows what is missing). Signed
    # in to GitHub and still not set is a real problem, so that one is marked.
    # Keep the notes short: a line must fit a phone screen (34 characters).
    if ! tool_ok git; then
        result_line 3 "Git" 0
    elif [ -n "$(git config --global user.name 2>/dev/null)" ] && [ -n "$(git config --global user.email 2>/dev/null)" ]; then
        result_line 3 "Git" 1 "name+email set"
    elif [ "$SIGNED_gh" -eq 1 ]; then
        result_line 3 "Git" 0 "no name+email"
    else
        result_line 3 "Git" 1
    fi
    result_signin_line 4 "GitHub" gh "$SIGNED_gh"
    result_signin_line 5 "Supabase" supabase "$SIGNED_supabase"
    result_signin_line 6 "Vercel" vercel "$SIGNED_vercel"
    if [ "$SKIP_CLAUDE_CODE" -eq 1 ]; then
        result_line 7 "Claude Code" 1 "skipped"
    else
        x=0; tool_ok claude && x=1; result_line 7 "Claude Code" "$x"
    fi
    echo "$bar"
}

if [ "$DIAGNOSE_ONLY" -eq 0 ]; then
    # Not in a $( ) sub-shell: result_line has to be able to set RESULT_OK.
    RESULT_TMP=$(mktemp /tmp/vca-setup-result.XXXXXX)
    build_result_list > "$RESULT_TMP"
    echo ""
    sed 's/^/  /' "$RESULT_TMP"
    echo ""
    if [ -n "$RESULT_FILE" ]; then
        cp "$RESULT_TMP" "$RESULT_FILE" && info "Result saved: $RESULT_FILE"
        {
            echo "VCA SETUP DETAILS  (for the workshop team)"
            echo "Finished : $(date '+%Y-%m-%d %H:%M:%S')"
            echo "Mac      : macOS $(sw_vers -productVersion 2>/dev/null) ($(uname -m)), route: ${INSTALL_ROUTE:-?}"
            echo "Account  : $(id -un)   shell: ${SHELL:-?}"
            echo ""
            printf '%-10s %-17s %-14s %s\n' Tool Status Version Path
            i=0
            while [ $i -lt ${#RES_TOOLS[@]} ]; do
                printf '%-10s %-17s %-14s %s\n' "${RES_TOOLS[$i]}" "${RES_STATUS[$i]}" "${RES_VERSION[$i]}" "${RES_PATH[$i]}"
                [ -z "${RES_NOTES[$i]}" ] || echo "           note: ${RES_NOTES[$i]}"
                i=$((i + 1))
            done
            echo ""
            echo "Signed in: GitHub=$SIGNED_gh  Supabase=$SIGNED_supabase  Vercel=$SIGNED_vercel   (1 = yes)"
            [ "$CAN_SIGN_IN" -eq 1 ] || echo "(Sign-ins were not offered in this run: no person at the window, or --no-sign-in.)"
            echo "Full log : $LOG_PATH"
        } > "$DETAILS_FILE"
        printf 'finished\nfinished: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" > "$STATUS_FILE"
    fi
    rm -f "$RESULT_TMP"
fi

say "=================================================================" "$C_CYAN"
if [ "$DIAGNOSE_ONLY" -eq 1 ]; then
    say "  Nothing was changed (diagnose only)." "$C_YELLOW"
else
    if [ "$RESULT_OK" -eq 1 ]; then
        say "  Everything is ready. There is nothing to send to the VCA team." "$C_GREEN"
    else
        say "  Some lines need attention - the ones marked ❌." "$C_YELLOW"
        say "  You don't need to fix them yourself. Send a picture of the list" "$C_YELLOW"
        say "  above to the VCA team on WhatsApp, and we will help you." "$C_YELLOW"
        if [ "$CAN_SIGN_IN" -eq 0 ] && [ "$all_good" -eq 1 ]; then
            say "  (To sign in, run this setup again in a normal Terminal window.)" "$C_GRAY"
        fi
    fi
    echo ""
    say "  WHAT NOW" ""
    say "    Using Claude? Go back to Claude - it shows you this result." ""
    say "    Then close Claude completely (Cmd + Q) and open it again," ""
    say "    so it can see the new tools." ""
    if [ "$all_good" -eq 0 ] && [ -n "$LOG_PATH" ]; then
        echo ""
        say "  For the team - the full log: $LOG_PATH" "$C_GRAY"
    fi
fi
if [ "$INSTALL_ROUTE" = direct ] && [ "$MAC_ARCH" = "arm64" ] && [ "$FORCE_DIRECT" -eq 0 ]; then
    echo ""
    say "  Tip: this Mac's macOS ($MAC_VER) is out of date. Everything above works," "$C_YELLOW"
    say "  but please update it when convenient (it's free): System Settings >" "$C_YELLOW"
    say "  General > Software Update." "$C_YELLOW"
fi
END_EPOCH=$(date +%s)
ELAPSED=$((END_EPOCH - START_EPOCH))
say "  Total time: $((ELAPSED / 60)) min $(printf '%02d' $((ELAPSED % 60))) sec" "$C_GRAY"
if [ "$DIAGNOSE_ONLY" -eq 0 ]; then
    say "  Backups: $BACKUP_DIR" "$C_GRAY"
fi
say "=================================================================" "$C_CYAN"
echo ""
# (Session log path is printed by the EXIT trap when LOG_PATH is set.)
