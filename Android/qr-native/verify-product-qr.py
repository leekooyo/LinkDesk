"""Run from any directory; no devices, endpoint calls or installation. Build APKs separately."""
import argparse
from hashlib import sha256
from pathlib import Path
import os
import re
import subprocess
import zipfile

HERE = Path(__file__).resolve().parent
ANDROID = HERE.parent
JAR = HERE / "libs/core-3.5.3.jar"
DIGEST = "8d8064c1636fdaef7189dd9055c7d59950a8940a12f2293956446ec3c109fd82"

def require(condition, message):
    if not condition:
        raise SystemExit(message)

def run(args):
    subprocess.run([str(x) for x in args], cwd=ANDROID, check=True)

def manifest_checks(tool):
    """Inspect binary manifests, not just source permissions."""
    for kind, name in [
        ("product", "app/build/outputs/apk/nonRoot/debug/app-nonRoot-debug.apk"),
        ("root", "app/build/outputs/apk/root/debug/app-root-debug.apk"),
        ("isolated", "qr-lab/build/outputs/apk/debug/qr-lab-debug.apk"),
    ]:
        apk = ANDROID / name
        perms = subprocess.check_output([tool, "dump", "permissions", apk], encoding="utf-8")
        tree = subprocess.check_output([tool, "dump", "xmltree", "--file", "AndroidManifest.xml", apk], encoding="utf-8")
        camera = "android.permission.CAMERA" in perms
        require(camera == (kind != "root"), "Unexpected camera capability in " + kind)
        if kind == "product":
            blocks = re.findall(r"E: activity \(line=[^\n]*\n((?:\s*A:[^\n]*\n)+)", tree)
            scan = [block for block in blocks if "com.limelight.qrproduct.AddQrActivity" in block]
            require(len(scan) == 1 and re.search(r":exported\([^)]*\)=false", scan[0]), "Scanner must be private")
        else:
            require("com.limelight.qrproduct.AddQrActivity" not in tree, "Unexpected product scanner in " + kind)
        if kind == "isolated":
            require(re.findall(r"uses-permission: name='([^']+)'", perms) == ["android.permission.CAMERA"], "Unexpected lab permission")
        if kind != "root":
            with zipfile.ZipFile(apk) as archive:
                require("assets/licenses/ZXing-LICENSE.txt" in archive.namelist(), "License missing")
        print(f"PASS {kind} manifest and packaging, SHA256={sha256(apk.read_bytes()).hexdigest()}", flush=True)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--windows-png", type=Path, help="optional Windows fixture with expiry 1800000120")
    ap.add_argument("--aapt2", type=Path, help="optional inspection of three locally built debug APKs")
    args = ap.parse_args()
    require(sha256(JAR.read_bytes()).hexdigest() == DIGEST, "ZXing digest mismatch")
    out = HERE / "build/product-fixtures"
    out.mkdir(parents=True, exist_ok=True)
    run(["javac", "--release", "17", "-encoding", "UTF-8", "-d", out, "-cp", JAR,
         "app/src/main/java/com/limelight/utils/QrPendingNotice.java",
         "app/src/main/java/com/limelight/utils/LinkDeskQrInvitation.java",
         "qr-native/src/main/java/com/limelight/qr/QrLuma.java",
         "qr-lab/src/main/java/com/limelight/qrlab/FixtureQrReader.java",
         "qr-native/QrProductFlowTest.java", "tests/LinkDeskQrInvitationTest.java", "qr-lab/tests/QrFrameTest.java"])
    cp = f"{out}{os.pathsep}{JAR}"
    extra = [args.windows_png.resolve()] if args.windows_png else []
    for name in ("LinkDeskQrInvitationTest", "QrProductFlowTest", "QrFrameTest"):
        run(["java", "-cp", cp, name] + ([] if name == "LinkDeskQrInvitationTest" else extra))
    if args.aapt2:
        manifest_checks(args.aapt2.resolve())

if __name__ == "__main__":
    main()
