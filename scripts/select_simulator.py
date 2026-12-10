"""Select an available iPhone on the newest installed stable iOS runtime."""
import json
import re
import subprocess

devices = json.loads(subprocess.check_output(
    ["xcrun", "simctl", "list", "devices", "available", "--json"], text=True
))["devices"]
candidates = []
for runtime, entries in devices.items():
    version = re.search(r"\.iOS-(\d+(?:-\d+)*)$", runtime)
    if not version:
        continue
    for device in entries:
        if device.get("isAvailable") and device["name"].startswith("iPhone"):
            candidates.append((
                tuple(map(int, version.group(1).split("-"))),
                device["name"] == "iPhone 17",
                device["name"],
                device["udid"],
            ))
if not candidates:
    raise SystemExit("No available iPhone simulator. Install an iOS runtime in Xcode.")
print(max(candidates)[3])
