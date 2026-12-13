"""Describe an already signature-verified universal direct APK."""
import hashlib
import json
import os
import re
import subprocess
import sys
import zipfile
from datetime import datetime, timezone
from pathlib import Path

out = Path("dist")
apk = out / "englishak-android.apk"
badging = subprocess.check_output([sys.argv[1], "dump", "badging", apk], text=True)
version, code = re.search(r"^version: ([\d.]+)\+(\d+)", Path("pubspec.yaml").read_text(), re.M).groups()
package = badging.splitlines()[0]
if (not package.startswith("package: name='com.elmahdi.englishak' ")
        or f"versionName='{version}'" not in package or f"versionCode='{code}'" not in package
        or " split=" in package or "application-debuggable" in badging):
    sys.exit("Unexpected Android manifest")
with zipfile.ZipFile(apk) as archive:
    for abi in ("arm64-v8a", "armeabi-v7a", "x86_64"):
        if f"lib/{abi}/libapp.so" not in archive.namelist():
            sys.exit(f"Missing Flutter runtime for {abi}")
stamp = datetime.now(timezone.utc).isoformat()
metadata = dict(versionName=version, versionCode=int(code), applicationId="com.elmahdi.englishak",
                asset=apk.name, bytes=apk.stat().st_size, sha256=hashlib.file_digest(apk.open("rb"), "sha256").hexdigest(),
                certificateSha256=os.environ["EXPECTED"].replace(":", "").lower(), builtAt=stamp,
                commit=os.environ["GITHUB_SHA"], runUrl=f"https://github.com/{os.environ['GITHUB_REPOSITORY']}/actions/runs/{os.environ['GITHUB_RUN_ID']}",
                tag=os.environ["GITHUB_REF_NAME"] if os.environ["GITHUB_REF_TYPE"] == "tag" else None)
(out / "release.json").write_text(json.dumps(metadata, indent=2) + "\n")
