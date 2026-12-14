"""Verify portable core boundaries and Xcode source membership without editing files."""
from pathlib import Path
import json
import re
import struct
import sys

root = Path(__file__).resolve().parent.parent
errors = []
project = (root / "MoneyLog.xcodeproj/project.pbxproj").read_text(encoding="utf-8-sig")
references = set(re.findall(r'path = "([^"]+\.swift)";', project))
sources = {p.relative_to(root).as_posix() for folder in ("App", "UITests")
           for p in (root / folder).rglob("*.swift")}
if sources != references:
    errors.append(f"Xcode sources differ. Missing {sources - references}. Stale {references - sources}.")

icon_set = root / "App/Assets.xcassets/AppIcon.appiconset"
try:
    icon_manifest = json.loads((icon_set / "Contents.json").read_text(encoding="utf-8"))
    icon_entry = next(image for image in icon_manifest["images"]
                      if image.get("idiom") == "universal" and image.get("platform") == "ios")
    icon_bytes = (icon_set / icon_entry["filename"]).read_bytes()
    if icon_bytes[:16] != b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR" or \
            struct.unpack(">II", icon_bytes[16:24]) != (1024, 1024):
        errors.append("App icon must be a 1024×1024 PNG.")
    project_template = (root / "project.yml").read_text(encoding="utf-8")
    if 'ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon' not in project_template:
        errors.append("App icon asset catalog is not configured in project.yml.")
    for scale, size in ((2, 120), (3, 180)):
        name = f"AppIcon60x60@{scale}x.png"
        png = (root / "App/Resources" / name).read_bytes()
        if png[:16] != b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR" or \
                struct.unpack(">II", png[16:24]) != (size, size):
            errors.append(f"{name} must be a {size}×{size} PNG.")
        if f'path = "App/Resources/{name}"' not in project:
            errors.append(f"{name} is missing from the Xcode project.")
    if "<key>CFBundleIcons</key>" not in (root / "App/Info.plist").read_text(encoding="utf-8"):
        errors.append("App icon is not declared in Info.plist.")
except (OSError, KeyError, StopIteration, ValueError) as error:
    errors.append(f"App icon asset is missing or invalid: {error}")

font = root / "App/Resources/Manrope-ExtraBold.ttf"
font_license = root / "App/Resources/Manrope-OFL.txt"
try:
    font_bytes = font.read_bytes()
    if font_bytes[:4] != b"\x00\x01\x00\x00":
        errors.append("Manrope-ExtraBold.ttf is not a TrueType font.")
    else:
        table_count = struct.unpack_from(">H", font_bytes, 4)[0]
        tables = {
            font_bytes[12 + index * 16:16 + index * 16]:
            struct.unpack_from(">I", font_bytes, 20 + index * 16)[0]
            for index in range(table_count)
        }
        os2_offset = tables.get(b"OS/2")
        if os2_offset is None or struct.unpack_from(">H", font_bytes, os2_offset + 4)[0] != 800:
            errors.append("Manrope-ExtraBold.ttf must have weight 800.")
    if "SIL OPEN FONT LICENSE" not in font_license.read_text(encoding="utf-8"):
        errors.append("Manrope font license is missing.")
    info = (root / "App/Info.plist").read_text(encoding="utf-8")
    if "<key>UIAppFonts</key>" not in info or "Manrope-ExtraBold.ttf" not in info:
        errors.append("Manrope is not registered in Info.plist.")
    for path in (font, font_license):
        relative = path.relative_to(root).as_posix()
        if f'path = "{relative}"' not in project:
            errors.append(f"{relative} is missing from the Xcode project.")
except OSError as error:
    errors.append(f"Manrope font resource is missing: {error}")

for path in (root / "Core/Sources/MoneyLogCore").rglob("*.swift"):
    imports = re.findall(r"^import (\w+)", path.read_text(encoding="utf-8"), re.MULTILINE)
    if set(imports) - {"Foundation", "CoreFoundation", "CSQLite"}:
        errors.append(f"Core depends on platform UI or transport: {path}")
    if "CSQLite" in imports and path.parent.name != "Storage":
        errors.append(f"SQLite access belongs in Storage: {path}")

for path in (root / "App/Pages").glob("*.swift"):
    if re.search(r"\bCK(?:Container|Record|Database)\b", path.read_text(encoding="utf-8")):
        errors.append(f"Page directly accesses CloudKit: {path}")
for path in (root / "App/Shared").rglob("*.swift"):
    if re.search(r"\b(?:AppModel|LedgerRepository|CloudHistorySync)\b", path.read_text(encoding="utf-8")):
        errors.append(f"Shared UI depends on application state: {path}")

if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)
print(f"Structure and Xcode membership checked for {len(sources)} Swift files.")
