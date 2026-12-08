"""Build a CurseForge-compatible addon ZIP without development files."""
from pathlib import Path
import re
import zipfile

root = Path(__file__).resolve().parents[1]
version = re.search(r"^## Version: (.+)$", (root / "ForeverBossStats.toc").read_text(), re.MULTILINE).group(1).strip()
output = root / "dist" / f"ForeverBossStats-{version}.zip"
output.parent.mkdir(exist_ok=True)
files = ["ForeverBossStats.toc", "Core.lua", "API.lua", "Announce.lua", "UI.lua",
         "README.md", "API.md", "CHANGELOG.md", "assets/icon.tga"]
with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
    for name in files:
        archive.write(root / name, f"ForeverBossStats/{name}")
with zipfile.ZipFile(output) as archive:
    assert archive.testzip() is None
    assert "ForeverBossStats/ForeverBossStats.toc" in archive.namelist()
    assert all(name.startswith("ForeverBossStats/") for name in archive.namelist())
print(output)
print(f"Verified {len(files)} files, {output.stat().st_size:,} bytes")
