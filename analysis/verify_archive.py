"""Archive verifier (Python 3 standard library only). Run from the archive root: python analysis/verify_archive.py
Checks: (1) SHA-256 inventory (SOURCE_SHA256.json) covers exactly the files present; (2) every app snapshot file equals the
git blob recorded in app/source-manifest.json (git blob SHA-1 recomputed); (3) CITATION.cff and .zenodo.json carry the
allmeta release v1.10.0 and DOI 10.5281/zenodo.24515927 and no unresolved tokens; (4) expected/paper_values.json gate
counts are internally consistent (pass <= n, same n for every variant); (5) text hygiene: no CR line endings or trailing
whitespace in archive tooling."""
import hashlib, json, os, sys

ok = True
def fail(msg):
    global ok
    ok = False
    print("FAIL:", msg)

pins = json.load(open("SOURCE_SHA256.json", encoding="utf-8"))
files = []
for root, dirs, fs in os.walk("."):
    dirs[:] = [d for d in dirs if not (root == "." and d in (".git", ".validate-work"))]
    for f in fs:
        p = os.path.relpath(os.path.join(root, f), ".").replace(os.sep, "/")
        if p != "SOURCE_SHA256.json":
            files.append(p)
if set(files) != set(pins):
    fail(f"inventory mismatch: missing {sorted(set(pins) - set(files))[:3]} extra {sorted(set(files) - set(pins))[:3]}")
for p, h in pins.items():
    if os.path.exists(p) and hashlib.sha256(open(p, "rb").read()).hexdigest() != h:
        fail(f"sha256 {p}")
print(f"inventory: {len(pins)} files checked")

man = json.load(open("app/source-manifest.json", encoding="utf-8"))
n = 0
for snap, info in man.items():
    for rel, blob in info["files"].items():
        data = open(os.path.join("app", snap, rel), "rb").read()
        sha1 = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
        n += 1
        if sha1 != blob:
            fail(f"app/{snap}/{rel} is not git blob {blob} of {info['repository']}@{info['commit']}")
print(f"app snapshots: {n} files equal their git blobs")

for f in ("CITATION.cff", ".zenodo.json"):
    t = open(f, encoding="utf-8").read()
    if "v1.10.0" not in t or "10.5281/zenodo.24515927" not in t or "<ALLMETA" in t:
        fail(f"{f} lacks the allmeta release v1.10.0 and DOI 10.5281/zenodo.24515927")
json.load(open(".zenodo.json", encoding="utf-8"))

exp = json.load(open("expected/paper_values.json", encoding="utf-8"))
ns = {}
for v, gates in exp.items():
    if v.startswith("_"):
        continue
    for g, c in gates.items():
        if not (0 <= c["pass"] <= c["n"]):
            fail(f"expected {v} {g}")
        ns.setdefault(g, set()).add(c["n"])
for g, s in ns.items():
    if len(s) != 1:
        fail(f"gate {g} has different denominators across variants: {sorted(s)}")

for root, dirs, fs in os.walk("."):
    if root.startswith(("./app", ".\\app", "./refsrc", ".\\refsrc", "./results", ".\\results", "./.git", ".\\.git", "./.validate-work", ".\\.validate-work")):
        continue
    for f in fs:
        if f.endswith((".R", ".js", ".py", ".md", ".ps1", ".json", ".cff")):
            t = open(os.path.join(root, f), "rb").read()
            if b"\r" in t:
                fail(f"CR line ending in {os.path.join(root, f)}")
            if any(l.endswith((b" ", b"\t")) for l in t.split(b"\n")):
                fail(f"trailing whitespace in {os.path.join(root, f)}")
print("ARCHIVE PASS" if ok else "ARCHIVE FAIL")
sys.exit(0 if ok else 1)
