"""Inventory normal and delay-load PE imports without executing any build output."""
import argparse
import hashlib
import json
from pathlib import Path
import pefile

def inventory(path):
    pe = pefile.PE(str(path), fast_load=True)
    try:
        pe.parse_data_directories(directories=[
            pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_IMPORT"],
            pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT"],
            pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_EXPORT"],
        ])
        imports = []
        for attr, delay in [("DIRECTORY_ENTRY_IMPORT", False),
                            ("DIRECTORY_ENTRY_DELAY_IMPORT", True)]:
            for entry in getattr(pe, attr, []):
                imports.append({
                    "dll": entry.dll.decode("ascii").lower(),
                    "delay": delay,
                    "symbols": [{"name": s.name.decode("ascii") if s.name else None,
                                 "ordinal": s.ordinal if not s.name else None}
                                for s in entry.imports],
                })
        exports = getattr(pe, "DIRECTORY_ENTRY_EXPORT", None)
        return {"file": path.name, "machine": pe.FILE_HEADER.Machine,
                "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                "imports": imports,
                "exports": [{"name": s.name.decode("ascii") if s.name else None,
                             "ordinal": s.ordinal,
                             "forwarder": s.forwarder.decode("ascii") if s.forwarder else None}
                            for s in exports.symbols] if exports else []}
    finally:
        pe.close()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    binaries = sorted(p for p in args.directory.iterdir()
                      if p.is_file() and p.suffix.lower() in (".exe", ".dll"))
    if not binaries:
        parser.error("no PE binaries found")
    files = [inventory(p) for p in binaries]
    if any(f["machine"] != 0x8664 for f in files):
        parser.error("expected x64 PE binaries only")
    output = args.directory / "windows-imports.json"
    output.write_text(json.dumps({"schema": 1, "files": files}, indent=2) + "\n",
                      encoding="utf-8")
    print(f"{output}: {len(files)} binaries, "
          f"{sum(len(i['symbols']) for f in files for i in f['imports'])} imports")

if __name__ == "__main__":
    main()
