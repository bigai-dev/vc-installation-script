#!/bin/bash
# =============================================================================
#  VIBE CODING ACADEMY - OFFICIAL SETUP
#  (c) 2026 Vibe Coding Academy. All Rights Reserved.
#  For authorised Vibe Coding Academy participants only.
# =============================================================================
#  The file Claude opens for the student (see CLAUDE_SETUP_GUIDE.md).
#  Opening it starts the Mac setup in a normal Terminal window, where the
#  student can type their Mac password and do the three sign-ins. The result
#  list is saved next to this file, where Claude reads it.
# =============================================================================
DIR="$(cd "$(dirname "$0")" && pwd)"
clear
echo ""
echo " Vibe Coding Academy - Workshop Setup"
echo " Keep this window open. It takes 10-30 minutes."
echo ""
if [ ! -f "$DIR/fix-vibecode-mac.sh" ]; then
    echo " ERROR: fix-vibecode-mac.sh is not in $DIR"
    printf 'missing-script\n' > "$DIR/vca-setup-status.txt"
    exit 1
fi
/bin/bash "$DIR/fix-vibecode-mac.sh" --result-dir="$DIR"
echo ""
echo " ================================================================="
echo "   This window has finished. Go back to Claude now."
echo "   You can close this window."
echo " ================================================================="
echo ""
