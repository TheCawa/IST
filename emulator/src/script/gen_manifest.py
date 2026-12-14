import hashlib, pathlib, re, sys

dist   = pathlib.Path(sys.argv[1])
header = pathlib.Path(sys.argv[2])

ver = re.search(r'IST_VERSION\s+"([^"]+)"',
                header.read_text(encoding="utf-8")).group(1)

EXCLUDE_NAMES    = {"update.txt", "emulator.cfg", "imgui.ini", "console_emu.exe"}
EXCLUDE_SUFFIXES = (".old", ".update")

lines = ["version=" + ver]
for p in sorted(dist.rglob("*")):
    if not p.is_file(): continue
    if p.name in EXCLUDE_NAMES or p.name.endswith(EXCLUDE_SUFFIXES): continue
    lines.append("%s|%d|%s" % (p.relative_to(dist).as_posix(),
                               p.stat().st_size,
                               hashlib.sha256(p.read_bytes()).hexdigest()))

(dist / "update.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
print("[MANIFEST] %d files, version %s" % (len(lines) - 1, ver))