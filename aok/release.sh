#!/bin/bash
# release.sh [publish] -- an AOK VM release from this checkout, on the Mac that signs: one archive, signed by the
# team, and from it the App Store IPA (for TestFlight: upload it with Apple's Transporter, since Xcode's own upload
# fails for this account) and the sideloaders' IPA (app/sideload-ipa.sh). "publish" then makes the GitHub release
# vVERSION-BUILD of emkey1/aok-vm, with the sideloaders' IPA (also as AOK-VM.ipa, for the permanent link
# .../releases/latest/download/AOK-VM.ipa), at the commit both were built from.
#
# The version and build are Build.xcconfig's MARKETING_VERSION and CURRENT_PROJECT_VERSION. App Store Connect takes
# a build number once, so raise CURRENT_PROJECT_VERSION, commit and push before a new one. Without "publish" it
# first shows what users have reported (triage.sh) and stops, until TRIAGED=BUILD says that has been gone through.
# Run it once without "publish", try the build (TestFlight's internal testing), then again with "publish": an
# archive of the same commit is used again, not rebuilt. Needs what app/build-app.sh needs (the sysroot with the
# engines in it, CodeSigning.xcconfig), the three machines in images/bundled (images/README.md), and gh signed in.
# Out: $OUT (~/aok-vm-work/archives): AOKVM-VERSION-BUILD.xcarchive, appstore-BUILD/, AOK-VM-VERSION-BUILD.ipa.
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
OUT=${OUT:-$HOME/aok-vm-work/archives}
DD=${DD:-$HOME/aok-vm-work/dd-repo}
REPO=emkey1/aok-vm
TESTFLIGHT=https://testflight.apple.com/join/wzDUq3rP
cd "$R"
V=$(sed -n 's/^MARKETING_VERSION = //p' Build.xcconfig)
B=$(sed -n 's/^CURRENT_PROJECT_VERSION = //p' Build.xcconfig)
TEAM=$(sed -n 's/^DEVELOPMENT_TEAM = //p' CodeSigning.xcconfig)
TAG=v$V-$B
ARCHIVE=$OUT/AOKVM-$V-$B.xcarchive
IPA=$OUT/AOK-VM-$V-$B.ipa
HEAD=$(git rev-parse HEAD)
mkdir -p "$OUT"

# A release names a commit anyone can fetch, and what was built from it alone.
if ! git diff --quiet HEAD; then
    [ "$1" = publish ] && { echo "uncommitted changes: commit and push them first" >&2; exit 1; }
    echo "note: uncommitted changes; this build cannot be published" >&2
fi
if [ "$1" = publish ]; then
    git fetch -q origin
    [ -n "$(git branch -r --contains HEAD)" ] || { echo "$HEAD is not pushed" >&2; exit 1; }
    ! gh release view "$TAG" -R $REPO > /dev/null 2>&1 || { echo "$TAG is released already" >&2; exit 1; }
fi

# What users have reported, before a build is made (README.md, "Releasing", step 1): this build is for fixing it.
if [ "$1" != publish ] && [ "$TRIAGED" != "$B" ]; then
    bash "$R/aok/triage.sh"
    echo "release.sh: go through the reports above first: fix what this build should, and download the Organizer's" \
        "crashes and feedback again if they are stale. Then: TRIAGED=$B bash aok/release.sh" >&2
    exit 1
fi

# The sysroot must hold our own libraries (app/libs-manifest.sh), and later the archive must have them.
bash "$R/aok/app/libs-manifest.sh" check

# The archive: again only if it was made from another commit (or from uncommitted changes).
if [ "$(cat "$ARCHIVE/aok-commit" 2> /dev/null)" != "$HEAD" ] || ! git diff --quiet HEAD; then
    rm -rf "$ARCHIVE" "$OUT/appstore-$B"
    echo "archiving AOK VM $V ($B) at ${HEAD:0:8}..."
    xcodebuild -scheme "AOK VM" -destination generic/platform=iOS -configuration Release ARCHS=arm64 \
        -derivedDataPath "$DD" -archivePath "$ARCHIVE" -skipPackagePluginValidation -skipMacroValidation \
        -allowProvisioningUpdates archive > "$OUT/archive-$B.log" 2>&1 ||
        { grep "error:" "$OUT/archive-$B.log" | sort -u | head -20; exit 1; }
    git diff --quiet HEAD && echo "$HEAD" > "$ARCHIVE/aok-commit"
fi
built=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$ARCHIVE/Products/Applications/AOK VM.app/Info.plist")
[ "$built" = "$B" ] || { echo "the archive is build $built, Build.xcconfig says $B" >&2; exit 1; }

bash "$R/aok/app/libs-manifest.sh" check "$ARCHIVE/Products/Applications/AOK VM.app"

# The App Store IPA.
# Named for the product (AOK VM.ipa since build 7, UTM SE.ipa before).
ASIPA=$(ls "$OUT/appstore-$B"/*.ipa 2> /dev/null | head -1)
if [ -z "$ASIPA" ]; then
    cat > "$OUT/appstore-options.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>export</string>
	<key>teamID</key><string>$TEAM</string>
	<key>signingStyle</key><string>automatic</string>
	<key>uploadSymbols</key><true/>
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
EOF
    xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/appstore-$B" \
        -exportOptionsPlist "$OUT/appstore-options.plist" -allowProvisioningUpdates > "$OUT/appstore-$B.log" 2>&1 ||
        { grep -i "error" "$OUT/appstore-$B.log" | head -10; exit 1; }
fi
ASIPA=$(ls "$OUT/appstore-$B"/*.ipa | head -1)
echo "App Store (Transporter): $ASIPA"

# The sideloaders' IPA.
bash "$R/aok/app/sideload-ipa.sh" "$ARCHIVE" "$IPA"

[ "$1" = publish ] || exit 0
NOTES=$(mktemp)
# The same IPA again as AOK-VM.ipa: the name the permanent link fetches,
# https://github.com/$REPO/releases/latest/download/AOK-VM.ipa (as Foray's README does with Foray.dmg).
LATEST=$(mktemp -d)
trap 'rm -rf "$NOTES" "$LATEST"' EXIT
cp "$IPA" "$LATEST/AOK-VM.ipa"
sed '1d' aok/RELEASE-NOTES.md > "$NOTES"
cat >> "$NOTES" <<EOF

## Installing

* **TestFlight:** $TESTFLIGHT
* **Sideloading:** \`$(basename "$IPA")\` (the same file as \`AOK-VM.ipa\`, which https://github.com/$REPO/releases/latest/download/AOK-VM.ipa always fetches from the newest release) is for AltStore, SideStore, Sideloadly and the like, which sign it again under your own Apple ID. AOK VM finds its App Groups under the names that signing gives them. "Share /AOK/persist" reaches iSH-AOK's /AOK/persist when iSH-AOK was sideloaded the same way, with the same Apple ID; otherwise it is a directory of AOK VM's own. A free Apple ID does not get the increased memory limit, and machines are sized to the memory the app is given.

Problems: https://github.com/$REPO/issues
EOF
gh release create "$TAG" -R $REPO --target "$HEAD" --title "AOK VM $V ($B)" --notes-file "$NOTES" "$IPA" "$LATEST/AOK-VM.ipa"
