"""Check iOS product wiring and its fail-closed source boundary without Xcode."""
from pathlib import Path
import plistlib
import re
import xml.etree.ElementTree as ET

C = Path(__file__).resolve().parent.parent
X = (C / "Moonlight.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
V = C / "Limelight/ViewControllers"

def require(test, message):
    if not test:
        raise AssertionError(message)

def phase(identifier):
    return X.split(f"{identifier} /* Sources */ = {{", 1)[1].split("\n\t\t};", 1)[0]

ios = phase("FB290CEA19B2C406004C83CF")
tv = phase("FB1A674F2132419700507771")
for name in ("LDQrScanViewController.m", "linkdesk_qr_contract.c"):
    require((V / name).is_file(), name)
    defs = re.findall(rf"([0-9A-F]{{24}}) /\* {re.escape(name)} in Sources \*/ = {{isa = PBXBuildFile; fileRef = ([0-9A-F]{{24}})", X)
    require(len(defs) == 1, f"missing/duplicate {name} build entry")
    build, ref = defs[0]
    require(f"{ref} /* {name} */ = {{isa = PBXFileReference;" in X, f"{name} file reference")
    require(f"{ref} /* {name} */," in X, f"{name} group membership")
    require(ios.count(build) == 1 and build not in tv, f"{name} target membership")

with (C / "Limelight/Limelight-Info.plist").open("rb") as f:
    mobile = plistlib.load(f)
with (C / "Moonlight TV/Info.plist").open("rb") as f:
    tvp = plistlib.load(f)
require("NSCameraUsageDescription" in mobile and "NSCameraUsageDescription" not in tvp, "iOS-only camera purpose")
require("NSMicrophoneUsageDescription" not in mobile, "scanner needs no audio")
require("CFBundleURLTypes" not in mobile, "do not register a QR URL route")
for path, klass, action in [("iPad", "LDDevices", "showQrScanner"), ("iPhone", "MainFrameViewController", "addHostClicked")]:
    storyboard_key = "UIMainStoryboardFile~ipad" if path == "iPad" else "UIMainStoryboardFile"
    story = ET.parse(C / (mobile[storyboard_key] + ".storyboard"))
    require(any(e.get("customClass") == klass for e in story.iter("viewController")), f"{path} primary device view")
    owner = (V / (klass + ".m")).read_text(encoding="utf-8")
    require(action in owner and "LDQrScanViewController *scanner = [LDQrScanViewController new]" in owner
            and "scanner.modalPresentationStyle = UIModalPresentationFullScreen" in owner, f"{path} scanner entry")
    require("[LDQrScanViewController hasCamera]" in owner, f"{path} camera gating")
source = (V / "LDQrScanViewController.m").read_text(encoding="utf-8")
header = (V / "LDQrScanViewController.h").read_text(encoding="utf-8")
for unwanted in ("openURL", "NSURL", "WebKit", "Network.", "http:", "https:", "NSUserDefaults",
                 "discoverHost", "PairManager", "TemporaryHost", "DataManager", "Log(", "NSLog(", "streamConfig"):
    require(unwanted not in source, f"scanner source crosses boundary: {unwanted}")
for required in ("AVMediaTypeVideo", "AVMetadataObjectTypeQRCode", "requestAccessForMediaType:", "ldqr_make_notice",
                 "No approval request was sent", "UIApplicationDidEnterBackgroundNotification",
                 "stopRunning", "clearNotice", "ldqr_notice_remaining"):
    require(required in source, f"missing scanner guard: {required}")
require("+ (BOOL)hasCamera;" in header and "callback" in header and "typedef" not in header,
        "scanner public API must not carry an authorization callback")
print("PASS iPad and iPhone entry; iOS-only build files/camera key; no URL, network, storage or host/authorization API")
