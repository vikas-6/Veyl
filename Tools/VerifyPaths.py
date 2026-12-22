"""Reject local paths in release resources and every Mach-O architecture."""
from pathlib import Path
import sys

def verify(root):
    if not (root / "Contents/MacOS/Veyl").is_file():
        raise SystemExit("Expected a built Veyl.app")
    markers = {"/Users/", "/private/tmp/", "/tmp/", "/var/folders/", "/Volumes/",
               str(Path.home()) + "/", str(Path.cwd().resolve()) + "/"}
    patterns = [s.encode(codec) for s in markers for codec in ("utf-8", "utf-16le", "utf-16be")]
    for file in root.rglob("*"):
        if file.is_file() and not file.is_symlink():
            data = file.read_bytes()
            if any(pattern in data for pattern in patterns):
                raise SystemExit(f"Local path in {file.relative_to(root)}")
    print("Release path check passed:", root.name)

if __name__ == "__main__":
    verify(Path(sys.argv[1]))
