"""Build a read-only, binary-searchable mobile lexicon from the Windows Rime pin."""
import hashlib
import re
import struct
import subprocess
import sys
from pathlib import Path

PIN = "da1fbe602e38f26db846fa10120ee64c2b0324c0"
FILES = {
    "8105": "1f9a42b91dea6982baee2551981780271aeffd78876662b9c9f324e56b37b120",
    "base": "0418d5103d8e40c8fff4b686a873ad03e9836cd0419ecae0b7e1e2526312dba0",
}
T9 = str.maketrans("abcdefghijklmnopqrstuvwxyz", "22233344455566677778889999")
out = Path(sys.argv[1])
out.parent.mkdir(parents=True, exist_ok=True)
entries = []
for name, digest in FILES.items():
    path = out.parent / name
    if not path.exists() or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        url = f"https://raw.githubusercontent.com/iDvel/rime-ice/{PIN}/cn_dicts/{name}.dict.yaml"
        subprocess.run(["curl", "-fsSL", "--retry", "3", url, "-o", path], check=True)
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        sys.exit(f"Bad dictionary checksum: {name}")
    for line in path.read_text(encoding="utf8").splitlines():
        if line.startswith("#"):
            continue
        fields = line.split("\t")
        if len(fields) < 3 or not fields[2].isdigit():
            continue
        text, spelling, weight = fields[:3]
        key = spelling.replace(" ", "")
        if not re.fullmatch("[a-z]{1,32}", key) or len(text) > 8:
            continue
        # Keep all single characters, and the most frequent phrases.
        entries.append((0 if name == "8105" else 1, -int(weight), key, text))

pairs = []
for _, weight, key, text in sorted(entries)[:180000]:
    for code in (key, key.translate(T9)):
        pairs.append((code, weight, text))
data = bytearray()
offsets = bytearray()
for code, _, text in sorted(pairs):
    offsets.extend(struct.pack("<I", len(data)))
    data.extend(f"{code}\0{text}\0".encode())
out.write_bytes(struct.pack("<I", len(pairs)) + offsets + data)
print(f"{len(pairs)} entries, {out.stat().st_size} bytes")
