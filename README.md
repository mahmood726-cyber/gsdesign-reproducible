# Group-sequential design in the browser: validation against the R packages gsDesign and rpact

Validated page: the allmeta group-sequential page (`gsdesign/index.html` with `shared/gsdesign.js`) as corrected on branch
`f1000/p27-gsdesign` of https://github.com/mahmood726-cyber/allmeta, commit `72fa15c765a937dfb4188946aaa0bd5079d1350c` (`app/fixed/`). Original engines
measured before correction: allmeta main at commit `9364429f8601dd5390712df42d32c4affbca6688` (`app/original/`) and the
AdaptSim page it was ported from, https://github.com/mahmood726-cyber/adaptsim at commit
`7f478f5f15c2056152d217b742ea122622881e9d` (`app/adaptsim/`). At archive build time the branch was not merged. Release: allmeta
v1.10.0, https://github.com/mahmood726-cyber/allmeta/releases/tag/v1.10.0; DOI 10.5281/zenodo.24515927.

## What is validated (two scopes, one page)

1. **Boundaries** against **gsDesign 3.11.0** (R 4.6.0): Lan–DeMets O'Brien–Fleming-type (`sfLDOF`), Pocock-type
   (`sfLDPocock`), power (`sfPower`) and Hwang–Shih–DeCani (`sfHSD`) spending; `gsDesign()` test types 1 (one-sided),
   2 (two-sided symmetric), 3 (binding β-spending futility) and 4 (non-binding), sample size via `n.fix`/`delta`.
   Quantities: bounds, information `n.I`, spending increments, crossing probabilities under θ = 0 and θ = δ, expected
   information, nominal p-values; plus spending-function values.
2. **Adaptive simulation** against **rpact 4.4.0**: two-group means, normal approximation, inverse-normal or
   group-sequential test statistic, non-binding futility, sample-size re-estimation to a conditional-power target
   (`getSimulationMeans`, including the help page's `calcSubjectsFunction` example), and exact operating characteristics
   (`getPowerMeans`).

The pre-registration (`PREREG.md`, written before any comparison; one amendment made before results) fixes corpora,
quantities, tolerances and planted defects.

| Gate | Corpus | Rule | Original allmeta | AdaptSim | Fixed |
|---|---|---|---:|---:|---:|
| 1a | 1,380 spending values; 373 designs (grid 320, unequal timing 48, gsDesign vignettes 5) at gsDesign defaults | 1e-9 | 3,186/15,208 | 2,630/15,208 | 15,208/15,208 (max 3.3e-11) |
| 1b | the 95 test-type-1 designs at gsDesign tol = 1e-12 | 1e-9 | 0/2,422 | 0/2,422 | 2,422/2,422 (max 3.3e-11) |
| 2 | replay of rpact getSimulationMeans raw data: 6 scenarios x 5 mean differences x 20,000 trials (1,341,871 stage rows) | 1e-9; flags exact | 0/10,735,398 | 0/10,735,398 | 10,735,398/10,735,398 (max 1.3e-14) |
| 3 | Monte Carlo, 100,000 trials: 24 group-sequential designs vs rpact getPowerMeans (exact) and the 6 scenarios vs rpact simulation | exact binomial (1e-6); 5 SE | 0/950 | 800/950 | 950/950 (max 2.7 SE, expected N) |

Tolerances: deterministic numbers |app − R| / max(1, |R|) ≤ 1e-9 (gates 1a, 1b, 2; flags exact); gate 3 per proportion the
exact central binomial interval (1 − 1e-6) around rpact's exact value, or the exact conditional two-sample binomial test
(p ≥ 1e-6) against rpact's own simulation, and 5 standard errors for expected sample size.

## Faults found and fixed (original allmeta = AdaptSim algorithm)

| Fault | Example | Original | gsDesign / rpact | Fixed |
|---|---|---:|---:|---:|
| Two-sided designs spent the O'Brien-Fleming function at the total alpha, not per side (gsDesign test.type 2) | B-K4-a0.025-b0.2-LDOF-t2 (the COLCORONA plan), first upper bound | 3.9199 | 4.3326 | 4.3326 |
| Same | same design, final upper bound | 2.0426 | 2.0141 | 2.0141 |
| Beta-spending futility solved under H0 instead of the design alternative; no sample-size inflation | B-K3-a0.025-b0.1-HSD_-4-t4, first lower bound | -2.5614 | -0.6593 | -0.6593 |
| Binding futility (H0-based) also moved the upper bounds | test.type 3 upper bounds, largest normalised difference | 0.10 | - | within 1e-9 |
| Run time exponential in K (nested Gauss-Legendre recursion) | all 64 designs with K = 6 | > 120 s (timeout) | - | < 1 s for K = 10 |
| No information inflation, crossing probabilities or expected information reported | 9,812 gate-1a checks (original allmeta) | absent | - | reported |
| AdaptSim only: A&S 26.2.17 normal CDF (max error 7.45e-8) | one-sided upper bounds, largest normalised difference | 6.5e-5 (original allmeta 4.3e-7) | - | 3.3e-11 |
| AdaptSim only: re-estimation changes N but not the test statistic; no replay of external statistics | gate 2; gate 3 scenarios S2-S5 | not representable | - | rpact rule |

## Reproduce

Requirements: R 4.6.0 with exactly gsDesign 3.11.0, rpact 4.4.0 and jsonlite 2.0.0; Node.js ≥ 18 (no npm modules);
Python 3 (standard library) for the verifier. Set `R_ENVIRON_USER` to an empty file (`NUL` on Windows) and `R_LIBS_USER` to
the library with the pinned versions. From the archive root:

```text
Rscript validate.R
python analysis/verify_archive.py
```

`validate.R` refuses other versions; SHA-256-checks the complete inventory (`SOURCE_SHA256.json`); refuses an existing
`.validate-work/`; regenerates the corpus and requires it byte-identical to `corpus/`; recomputes the gsDesign and rpact
references from scratch (the seeded rpact raw simulation data must reproduce `results/replay_sha256.json`); runs the fixed
app in Node exactly as the page loads it; compares the fixed app, and the archived outputs of the two original engines, with
the fresh references; runs the three planted defects (each must fail); and requires every count to equal
`expected/paper_values.json`. Final lines:

```text
Version check PASS (node v24.13.0)
Input SHA-256 checks PASS: <n> files
Corpus regeneration PASS (byte-identical)
rpact replay data reproduced: 6 files, SHA-256 identical
Planted defect P1 (...): gate1a 15207/15208 -> FAIL as required
Planted defect P2 (...): gate1a 15188/15208 -> FAIL as required
Planted defect P3 (...): gate2 10735397/10735398 -> FAIL as required
fixed    gate1a 15208/15208 checks pass - matches expected/paper_values.json
fixed    gate1b 2422/2422 checks pass - matches expected/paper_values.json
fixed    gate2  10735398/10735398 checks pass - matches expected/paper_values.json
fixed    gate3  950/950 checks pass - matches expected/paper_values.json
original gate1a 3186/15208 checks pass - matches expected/paper_values.json
...
adaptsim gate3  800/950 checks pass - matches expected/paper_values.json
Runtime: ... seconds
10753978/10753978 checks pass (fixed app, allmeta 72fa15c765a937dfb4188946aaa0bd5079d1350c)
```

Fresh validation: `results/validate_git_archive.log` is the complete output of `Rscript validate.R` run from a `git archive`
export of archive commit c53cd30 extracted to an empty directory (R 4.6.0, gsDesign 3.11.0, rpact 4.4.0, Node 24.13.0;
runtime 1,110 s; exit status 0); `python analysis/verify_archive.py` in the same copy printed ARCHIVE PASS. The first such
run (commit 5843d02) failed closed at the corpus check — under `sys.source(keep.source = FALSE)` R kept no parse data, so the
vignette scanner found no calls; fixed in c53cd30. `results/build.log` is the archive build (`analysis/build_results.R`).

The original engines are not re-run by `validate.R` (about 1.3 hours, because their run time is exponential in the
number of looks); their outputs are archived in `results/app_original.json` and `results/app_adaptsim.json` and can be
regenerated with `node harness/run_app.js original app/original <dir>` (and `adaptsim app/adaptsim/adaptsim.html`).

## Method notes

- The fixed engine reproduces gsDesign's own numerical method (Jennison–Turnbull grid, r = 18, Simpson weights; the
  Newton bound iteration of `gsbound.c`/`gsbound1.c`; R's `uniroot`/Brent for maximum information; ±20 sentinels), so
  agreement shows faithful implementation of gsDesign, not exactness of either.
- Gate 1b (gsDesign `tol = 1e-12`) covers test types 1 and 4 only (PREREG amendment): types 2 and 3 call inner routines at
  the hard-coded `tol = 1e-6` and stop below it; type 4 also stopped at every ladder tolerance (1e-12, 1e-11, 1e-10), so
  1b contains the 95 type-1 designs.
- Replay (gate 2): rpact's raw data (`getData`) of 20,000 trials per mean difference per scenario; the app is given only the
  stage-wise z statistics and must reproduce every other column.
- Two-sided convention: the app's two-sided α is the total; gsDesign `alpha` = α/2 (test type 2).
- Timeouts: original-engine designs exceeding 120 s wall time count as failures. Designs were run two at a time; every
  timeout was retried alone, except that once a design of a given class (K, sidedness, futility) had timed out alone, its
  class-mates were not re-run (the engines' run time depends only on these).
- AdaptSim's re-estimation rule is not rpact's (it changes the sample size but not the test statistic), and AdaptSim
  cannot replay external statistics: its gate-2 checks and the gate-3 checks of scenarios S2–S5 count as failures.

## Limits

- Comparisons ran in Node.js (the page's scripts in a vm context); Microsoft Edge (headless) was used only for figure capture.
- Scope: the four spending families; no Wang–Tsiatis/character spending, survival, binary or multi-arm designs, Fisher's
  combination test, t statistics or unequal allocation in the simulation panel.
- Only 5 of 31 vignette `gsDesign()` calls were in scope under the pre-registered extraction rule
  (`corpus/vignette_designs.csv` gives the reason for each exclusion).
- Only R 4.6.0 with the pinned versions was used.

## Layout

`app/` snapshots (`fixed/`, `original/`, `adaptsim/`; `source-manifest.json` with git blob hashes; each has a `COMMIT`
file). `corpus/` the generated corpus. `oracle/` R scripts (corpus, gsDesign and rpact references, worked example).
`harness/` Node loader and runner. `analysis/` comparison, planted defects, versions, verifier and auxiliary numbers.
`results/` archived outputs, comparison reports and logs. `expected/paper_values.json` pins the counts. `figures/` capture,
TIFF conversion and the captured figures. `refsrc/` the gsDesign 3.11.0 vignettes scanned for corpus D (GPL-licensed
upstream text). MIT applies to the archive tooling.
