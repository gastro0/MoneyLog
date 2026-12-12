"""Check the simulator test command without requiring macOS in Linux CI."""

import json
import os
import platform
from pathlib import Path
import shutil
import subprocess
import tempfile

source = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    scripts = root / "scripts"
    scripts.mkdir()
    for name in ("test-ios.sh", "select_simulator.py"):
        shutil.copy2(source / name, scripts / name)

    mock_bin = root / "bin"
    mock_bin.mkdir()
    xcrun = mock_bin / "xcrun"
    xcrun.write_text("""#!/bin/sh
if [ "$1" = simctl ] && [ "$2" = list ]; then
  printf '%s\\n' '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-5":[{"name":"iPhone 17","isAvailable":true,"udid":"SIMULATOR-TEST"}]}}'
elif [ "$1" = simctl ] && [ "$2" = bootstatus ]; then
  exit 0
else
  exit 1
fi
""", encoding="utf-8")
    xcrun.chmod(0o755)

    xcodebuild = mock_bin / "xcodebuild"
    xcodebuild.write_text("""#!/usr/bin/env python3
import json
import os
import sys
with open(os.environ["CAPTURE_XCODEBUILD"], "w", encoding="utf-8") as capture:
    json.dump(sys.argv[1:], capture)
""", encoding="utf-8")
    xcodebuild.chmod(0o755)

    capture = root / "xcodebuild-args.json"
    environment = os.environ.copy()
    environment["PATH"] = str(mock_bin) + os.pathsep + environment["PATH"]
    environment["CAPTURE_XCODEBUILD"] = str(capture)
    subprocess.run(["bash", str(scripts / "test-ios.sh")], cwd=root,
                   env=environment, check=True)
    arguments = json.loads(capture.read_text(encoding="utf-8"))
    assert "-destination" in arguments
    assert "platform=iOS Simulator,id=SIMULATOR-TEST" in arguments
    assert f"ARCHS={platform.machine()}" in arguments
    assert "ONLY_ACTIVE_ARCH=YES" in arguments
    assert "CODE_SIGNING_ALLOWED=NO" in arguments
    assert arguments[-1] == "test"
print("Simulator test command uses the selected host architecture.")
