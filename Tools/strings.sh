#!/bin/zsh
# Controlla le traduzioni: estrae dal compilatore i testi localizzabili del codice
# e segnala, per ogni lingua, le chiavi mancanti o non più usate.
#   Tools/strings.sh
set -euo pipefail
cd "${0:A:h}/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

swift build -c debug --build-path "$tmp/build" \
    -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$tmp/strings" >"$tmp/log" 2>&1 || { cat "$tmp/log"; exit 1; }

/usr/bin/python3 -I - "$tmp/strings" Resources <<'PY'
import json, pathlib, plistlib, subprocess, sys
src, res = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
keys = {e["key"] for f in src.glob("*.stringsdata")
        for e in json.loads(f.read_text())["tables"].get("Localizable", [])}
print(f"{len(keys)} testi nel codice")
for lproj in sorted(res.glob("*.lproj")):
    if lproj.name == "it.lproj":
        continue
    data = subprocess.run(["plutil", "-convert", "xml1", "-o", "-", str(lproj / "Localizable.strings")],
                          capture_output=True, check=True).stdout
    have = set(plistlib.loads(data))
    missing, unused = sorted(keys - have), sorted(have - keys)
    print(f"{lproj.stem}: {len(missing)} mancanti, {len(unused)} non usate")
    for k in missing: print(f"  + {k!r}")
    for k in unused: print(f"  - {k!r}")
PY
