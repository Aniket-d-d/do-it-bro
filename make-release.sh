#!/usr/bin/env bash
# Builds do-it-bro.app and packages it for the GitHub Release.
#
# Usage:  ./make-release.sh
# Output: do-it-bro.zip (stable name — the landing page download link
#         points at releases/latest/download/do-it-bro.zip) + SHA256.
set -euo pipefail
cd "$(dirname "$0")"

ZIP_NAME="do-it-bro.zip"

# 1. Build the .app bundle (Info.plist, icon, ad-hoc signing)
./build-app.sh

# 2. Secret scan — refuse to package if anything key-shaped is in the source
echo "▸ scanning for secrets"
if grep -rniE "(sk_[a-z0-9]{12,}|api[_-]?key[\"' ]*[:=][\"' ]*[a-z0-9]{16,})" \
    --include="*.swift" --include="*.sh" --include="*.md" --include="*.html" \
    --include="*.json" --include="*.plist" Sources README.md docs 2>/dev/null | \
    grep -v "api-subscription-key"; then
    echo ""
    echo "❌ Secret-scan found a match above — RELEASE ABORTED."
    echo "   Inspect the match. If it's a real key: rotate it in the Indus"
    echo "   dashboard, remove it from the source, then re-run."
    exit 1
fi
echo "  clean ✓"

# 3. Zip the app (ditto preserves the bundle structure + exec permissions)
echo "▸ packaging $ZIP_NAME"
rm -f "$ZIP_NAME"
ditto -c -k --sequesterRsrc --keepParent build/do-it-bro.app "$ZIP_NAME"

# 4. Checksum for the release notes
echo ""
echo "✅ Release artifact ready:"
echo "   $(du -h "$ZIP_NAME" | cut -f1)  $ZIP_NAME"
shasum -a 256 "$ZIP_NAME"
echo ""
echo "Next: GitHub → Releases → Draft new release → tag v0.1.0 →"
echo "      attach $ZIP_NAME → paste the checksum into the notes → Publish."
