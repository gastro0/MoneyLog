"""Verify portable core boundaries and Xcode source membership without editing files."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parent.parent
errors = []
project = (root / "MoneyLog.xcodeproj/project.pbxproj").read_text(encoding="utf-8-sig")
references = set(re.findall(r'path = "([^"]+\.swift)";', project))
sources = {p.relative_to(root).as_posix() for folder in ("App", "UITests")
           for p in (root / folder).rglob("*.swift")}
if sources != references:
    errors.append(f"Xcode sources differ. Missing {sources - references}. Stale {references - sources}.")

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
