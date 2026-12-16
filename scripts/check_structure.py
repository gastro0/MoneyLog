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

font_license = root / "App/Resources/Manrope-OFL.txt"
try:
    info = (root / "App/Info.plist").read_text(encoding="utf-8")
    for weight, expected in (("Medium", 500), ("SemiBold", 600), ("ExtraBold", 800)):
        font = root / f"App/Resources/Manrope-{weight}.ttf"
        font_bytes = font.read_bytes()
        if font_bytes[:4] != b"\x00\x01\x00\x00":
            errors.append(f"{font.name} is not a TrueType font.")
            continue
        table_count = struct.unpack_from(">H", font_bytes, 4)[0]
        tables = {
            font_bytes[12 + index * 16:16 + index * 16]:
            struct.unpack_from(">I", font_bytes, 20 + index * 16)[0]
            for index in range(table_count)
        }
        os2_offset = tables.get(b"OS/2")
        if os2_offset is None or struct.unpack_from(">H", font_bytes, os2_offset + 4)[0] != expected:
            errors.append(f"{font.name} must have weight {expected}.")
        if font.name not in info:
            errors.append(f"{font.name} is not registered in Info.plist.")
        if f'path = "{font.relative_to(root).as_posix()}"' not in project:
            errors.append(f"{font.name} is missing from the Xcode project.")
    if "SIL OPEN FONT LICENSE" not in font_license.read_text(encoding="utf-8"):
        errors.append("Manrope font license is missing.")
    if "<key>UIAppFonts</key>" not in info:
        errors.append("Manrope fonts are not registered in Info.plist.")
    if f'path = "{font_license.relative_to(root).as_posix()}"' not in project:
        errors.append("Manrope font license is missing from the Xcode project.")
except OSError as error:
    errors.append(f"Manrope font resource is missing: {error}")

palette = (root / "App/Shared/UI/Color.swift").read_text(encoding="utf-8")
def contrast_against_white(color):
    channels = [int(color[index:index + 2], 16) / 255 for index in (0, 2, 4)]
    linear = [value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4
              for value in channels]
    luminance = sum(value * factor for value, factor in zip(linear, (0.2126, 0.7152, 0.0722)))
    return 1.05 / (luminance + 0.05)

for role in ("ink", "expense"):
    match = re.search(rf'static let {role} = Color\(hex: "([0-9A-Fa-f]{{6}})"\)', palette)
    if not match or contrast_against_white(match.group(1)) < 4.5:
        errors.append(f"{role} must provide at least 4.5:1 contrast against white.")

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
