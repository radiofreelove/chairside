#!/bin/bash
# Gives Xcode the certificate and the provisioning profile for one build.
#
# It reads three secrets from the environment:
#   CERTIFICATE_P12        the certificate with its private key, as base64
#   CERTIFICATE_PASSWORD   the password of that file
#   PROVISIONING_PROFILE   the App Store profile, as base64
#
# The certificate goes into a keychain of its own, which the workflow deletes at
# the end. The names that the build needs go to the next steps through
# GITHUB_ENV.
set -euo pipefail
umask 077

: "${CERTIFICATE_P12:?The secret with the certificate is missing.}"
: "${CERTIFICATE_PASSWORD:?The secret with the password of the certificate is missing.}"
: "${PROVISIONING_PROFILE:?The secret with the provisioning profile is missing.}"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The certificate.
keychain="$RUNNER_TEMP/signing.keychain-db"
keychain_password=$(openssl rand -hex 24)
base64 --decode <<<"$CERTIFICATE_P12" > "$work/certificate.p12"
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 7200 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$work/certificate.p12" -k "$keychain" -f pkcs12 \
  -P "$CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s \
  -k "$keychain_password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain" login.keychain-db

# The profile.
base64 --decode <<<"$PROVISIONING_PROFILE" > "$work/profile"
security cms -D -i "$work/profile" > "$work/profile.plist"
read_profile() { /usr/libexec/PlistBuddy -c "Print :$1" "$work/profile.plist"; }
uuid=$(read_profile UUID)
name=$(read_profile Name)
team=$(read_profile TeamIdentifier:0)
app=$(read_profile Entitlements:application-identifier)
if [ "$app" != "$team.com.readchairside.app" ]; then
  echo "::error::The provisioning profile belongs to $app."
  exit 1
fi
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profiles"
cp "$work/profile" "$profiles/$uuid.mobileprovision"
echo "The profile \"$name\" is valid until $(read_profile ExpirationDate)."

# How the finished app is packed.
cat > "$RUNNER_TEMP/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>export</string>
	<key>signingStyle</key>
	<string>manual</string>
	<key>teamID</key>
	<string>$team</string>
	<key>provisioningProfiles</key>
	<dict>
		<key>com.readchairside.app</key>
		<string>$uuid</string>
	</dict>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
	<key>uploadSymbols</key>
	<true/>
</dict>
</plist>
PLIST
plutil -lint "$RUNNER_TEMP/export.plist"

{
  echo "SIGNING_TEAM=$team"
  echo "SIGNING_PROFILE=$uuid"
} >> "$GITHUB_ENV"
