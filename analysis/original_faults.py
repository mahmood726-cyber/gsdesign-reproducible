"""Summaries of the original engines' gate-1a failures quoted in the paper and README (reads results/comparison_*.json).
usage: python analysis/original_faults.py  -> results/original_faults.json"""
import collections, json, re

def tt(i):
    m = re.search(r"-t([1-4])$", i)
    return m.group(1) if m else "D"

out = {}
for v in ("original", "adaptsim"):
    g = json.load(open(f"results/comparison_{v}.json", encoding="utf-8"))["gates"]["gate1a"]
    f = g["fails"]
    num = lambda xs: [x["diff"] for x in xs if x.get("diff") is not None]
    sel = lambda kind, t: [x for x in f if x["what"].startswith(kind + "[") and tt(x["id"]) == t]
    r = {"pass": g["pass"], "n": g["n"], "fails_by_quantity": dict(collections.Counter(x["what"].split("[")[0] for x in f))}
    for t in "1234":
        d = num(sel("upper_bound", t))
        r[f"t{t}_upper_bound_fail_with_value"] = len(d)
        r[f"t{t}_upper_bound_max_diff"] = max(d) if d else None
    d = num([x for x in f if x["id"].startswith("A-")])
    r["spending_fails"] = len([x for x in f if x["id"].startswith("A-")])
    r["spending_max_diff"] = max(d) if d else None
    d = num(sel("lower_bound", "4"))
    r["t4_lower_bound_max_diff"] = max(d) if d else None
    r["missing_output_checks"] = len([x for x in f if "no app output" in x["what"]])
    app = json.load(open(f"results/app_{v}.json", encoding="utf-8"))
    st = collections.Counter(d["default"]["status"] for d in app["designs"])
    r["design_status"] = dict(st)
    r["timeout_K"] = sorted({d["id"].split("-")[1] for d in app["designs"] if d["default"]["status"] == "timeout"})
    col = next(d for d in app["designs"] if d["id"] == "B-K4-a0.025-b0.2-LDOF-t2")["default"]
    r["colcorona_upper_bound"] = col.get("upper_bound")
    out[v] = r
json.dump(out, open("results/original_faults.json", "w", encoding="utf-8", newline="\n"), indent=1)
print(json.dumps(out, indent=1))
