#!/bin/bash
# TRIAL: builds a small program that makes every kind of call for which Apple
# wants a reason, and shows whether ios/check_release.sh finds each of them.
# This file leaves again.
set -u
work=$(mktemp -d)
app="$work/Chairside.app"
mkdir -p "$app"
cat > "$work/main.swift" <<'SWIFT'
import Foundation
import UIKit

var info = stat()
var disk = statfs()
let url = URL(fileURLWithPath: "/tmp")
print(ProcessInfo.processInfo.systemUptime, mach_absolute_time())
print(stat("/tmp", &info), lstat("/tmp", &info), statfs("/tmp", &disk))
let file = try FileManager.default.attributesOfItem(atPath: "/tmp")
print(file[.modificationDate] as Any, file[.creationDate] as Any)
let volume = try FileManager.default.attributesOfFileSystem(forPath: "/tmp")
print(volume[.systemFreeSize] as Any, volume[.systemSize] as Any)
let values = try url.resourceValues(forKeys: [
  .contentModificationDateKey, .creationDateKey,
  .volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey,
])
print(values.contentModificationDate as Any, values.volumeTotalCapacity as Any)
print(UITextInputMode.activeInputModes.count)
SWIFT
xcrun -sdk iphonesimulator swiftc -O \
  -target "$(uname -m)-apple-ios17.0-simulator" -o "$app/Chairside" "$work/main.swift"
strip -x "$app/Chairside" || true
cp ios/Chairside/Resources/PrivacyInfo.xcprivacy ios/Chairside/Resources/Info.plist "$app/"
echo "TRIAL a program with every such call:"
ios/check_release.sh "$app"
echo "TRIAL it ended with $?"
