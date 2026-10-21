# PREREG — paper 27: group-sequential boundaries (allmeta `gsdesign/`) and adaptive-trial simulation, validated against gsDesign and rpact

Written 2026-10-21, BEFORE any app-vs-R result was produced (no R run had been made in this lane; gsDesign and rpact were not yet
installed). Any later change to this file is logged in the "Amendments" section at the end with date and reason; the original text
is never edited.

## 1. Software under test
- **Primary (scope 1, boundaries):** allmeta `gsdesign/index.html` + `shared/gsdesign.js` (engine `window.AlmGSDesign`), loaded in node
  exactly as the page loads it (`shared/build-info.js`, then `shared/gsdesign.js`, evaluated in one global context with `window`
  defined). Baseline = allmeta commit `9364429f8601dd5390712df42d32c4affbca6688` ("original page").
- **Scope 2 (adaptive simulation):** AdaptSim (`mahmood726-cyber/adaptsim`, branch master, `adaptsim.html`, the engine the allmeta
  module was ported from). Its boundary engine (`computeBoundaries`) and its Monte Carlo worker (the string returned by
  `buildWorkerCode()`, run in node with a stub `self`) are the "original" scope-2 implementation.
- Fixes are made only in allmeta on branch `f1000/p27-gsdesign` (the brief forbids commits elsewhere). If the simulation has to be
  fixed, the fixed simulation lives in allmeta `shared/gsdesign.js` and is exposed on the `gsdesign/` page, so that ONE validated page
  covers both scopes. Original-vs-fixed counts are reported for every gate.

## 2. Oracles (pinned; validate.R must stop if any differs)
- R 4.6.0; gsDesign **3.11.0**; rpact **4.4.0**; jsonlite (version recorded). Lane-local library `Rlib/`.

## 3. Conventions mapped between app and R
- gsDesign `alpha` is one-sided. App one-sided mode: app α = gsDesign `alpha`. App two-sided (symmetric) mode = gsDesign
  `test.type = 2`; app α (total two-sided) = 2 × gsDesign `alpha`.
- Design drift: `n.fix = 1`, `delta = 0` (so δ = z₁₋α + z₁₋β and `n.I` = information inflation relative to a fixed design).
- Numerical grid: gsDesign default `r = 18` in both.
- Spending families: O'Brien–Fleming-type `sfLDOF`, Pocock-type `sfLDPocock`, power `sfPower(ρ)`, Hwang–Shih–DeCani `sfHSD(γ)`.

## 4. Corpus (fixed now)
**A. Spending-function values.** Families: sfLDOF; sfLDPocock; sfPower ρ ∈ {0.5, 1, 2, 3, 4}; sfHSD γ ∈ {−8, −4, −2, −1, 0, 1, 2, 4}.
α ∈ {0.0125, 0.025, 0.05, 0.1}. t ∈ {0.001, 0.01, 0.05, 0.10, 0.15, …, 0.95, 0.99, 1} (22 values). Quantity: cumulative spend.

**B. Pre-registered design grid (320 designs).** K ∈ {2,3,4,5,6} equally spaced looks × α ∈ {0.025, 0.05} × β ∈ {0.1, 0.2} ×
family ∈ {sfLDOF, sfLDPocock, sfPower ρ = 3, sfHSD γ = −4} × test.type ∈ {1, 2, 3, 4}. For test.type 3/4 the lower (β-spending)
function is the same family and parameter as the upper.

**C. Unequal timing (48 designs).** timing ∈ {(0.3, 0.6, 1), (0.5, 0.75, 1), (0.2, 0.4, 0.7, 1)} × the four families × test.type
1–4, α = 0.025, β = 0.1.

**D. gsDesign vignette designs.** Every `gsDesign(...)` call in the vignettes shipped in the gsDesign 3.11.0 source tarball whose
arguments are within app scope (test.type 1–4; `sfu`/`sfl` among the four families above or defaults that resolve to them; no
`gsSurv`/`nSurv`/binomial wrappers; `n.I` not user-fixed, or fixed and then evaluated as given). Each candidate call is listed in
`corpus/vignette_designs.csv` with include/exclude and the reason.

For B–D the quantities compared per design are: upper bounds b₁…b_K; lower bounds a₁…a_K (types 2–4); information `n.I`₁…`n.I`_K;
upper and lower crossing probabilities at θ = 0 and θ = δ (per look); expected information `en` at θ = 0 and θ = δ; upper and lower
spending increments; nominal one-sided p-values Φ(−b_k).
Designs on which gsDesign itself errors are excluded from comparison and listed with the error (count reported).

**E. Adaptive / simulation designs (rpact 4.4.0).** Two-group means, normal approximation, allocation 1:1, σ = 5,
alternatives (mean differences) 0, 1, 2, 3, 4:
- S1 rpact help example: `getDesignInverseNormal(typeOfDesign = "OF", futilityBounds = c(0, 0))`, plannedSubjects (20, 40, 60), no
  sample-size re-estimation (SSR).
- S2 same design with SSR at conditional power 0.8, minNumberOfSubjectsPerStage (NA, 20, 20), maxNumberOfSubjectsPerStage (NA, 80, 80).
- S3 same design, SSR only at the first interim; stage-3 size = stage-2 size (the help page's `calcSubjectsFunction` example).
- S4 `getDesignInverseNormal(kMax = 2, typeOfDesign = "asOF")`, planned (40, 80), SSR CP 0.9, min (NA, 40), max (NA, 160),
  thetaH1 = 2, stDevH1 = 5 (fixed-effect SSR).
- S5 `getDesignInverseNormal(kMax = 3, typeOfDesign = "asP", futilityBounds = c(-0.5, 0))`, planned (30, 60, 90), SSR CP 0.8,
  min (NA, 30, 30), max (NA, 120, 120).
- S6 `getDesignGroupSequential(kMax = 3, typeOfDesign = "asOF")`, planned (20, 40, 60), no SSR.
- G (fixed group-sequential OC grid, exact reference): `getDesignGroupSequential(kMax ∈ {2,3,4}, alpha = 0.025, sided = 1,
  typeOfDesign ∈ {asOF, asP, asKD (gammaA = 3), asHSD (gammaA = −4)})`, futility none or non-binding futilityBounds all 0;
  plannedSubjects (60/K)·(1, …, K), i.e. maximum 60 (24 designs × 5 alternatives).
Where an rpact design type is outside the app's four spending families (S1–S3 "OF"), rpact's critical values are passed to the app
engine as input; this is flagged in the results.

## 5. Gates and tolerances
**Gate 1 (deterministic, boundaries; corpora A–D).** Pass iff |app − R| ≤ 1e-9 × max(1, |R|) for every number.
- **1a (what users see):** R reference = gsDesign at its defaults (`tol = 1e-6`, `r = 18`); app engine at its defaults (the page's
  configuration).
- **1b (tight):** R reference at `tol = 1e-12` (if gsDesign stops with an error for a design at 1e-12, the reference for that design
  uses 1e-11, then 1e-10; the tolerance in use is recorded per design); the app engine is called with the same `tol`.
Bounds and `n.I` are iterative (Newton steps in gsDesign's C code; `uniroot`/Brent root finding in its R code). The tolerance is
nevertheless 1e-9 because the app reproduces the same discretisation (Jennison–Turnbull grid, `r = 18`, Simpson weights) and the same
iteration schemes (same starting values, Newton updates and stopping rule; Brent's zeroin as in R's `uniroot`), so app and R iterates
coincide up to floating-point summation-order effects (~1e-15). A root-finder path that diverges because of such effects can produce
a difference up to the iteration tolerance; any such case is reported as a FAIL with its diagnosis, not re-toleranced.
Infinite R values (absent bounds) must be matched by the same infinity/absence in the app. Missing app output for any R number =
FAIL (fail-closed).

**Gate 2 (deterministic, adaptive replay; S1–S6).** rpact `getSimulationMeans(..., maxNumberOfIterations = 20000, seed = fixed)`
raw data (`getData()`): per iteration and stage, the stage-wise test statistic is fed to the app engine, which must reproduce, for
every row, the stage sample size, cumulative subjects, combination/overall test statistic, effect estimate, conditional power achieved,
reject / futility / trial-stop flags, and, per alternative, rpact's summary outputs (overallReject, rejectPerStage, futilityPerStage,
futilityStop, earlyStop, expectedNumberOfSubjects, sampleSizes, conditionalPowerAchieved). Continuous values: 1e-9 × max(1, |R|)
(non-iterative); flags: exact.

**Gate 3 (stochastic, app's own random numbers).**
- G grid: app Monte Carlo (100,000 trials per design × alternative) vs rpact EXACT `getPowerMeans(normalApproximation = TRUE)`:
  each proportion (overall rejection, rejection per stage, futility per stage) passes iff the app count lies inside the central
  1 − 1e-6 binomial interval of Binomial(N, p_R); expected sample size passes iff |diff| ≤ 5 × SE (SE from the exact stopping
  distribution).
- S1–S6: app Monte Carlo (100,000 per alternative) vs rpact simulation (100,000 per alternative, fixed seed): proportions pass iff the
  two-sided exact conditional binomial test of equal proportions has p ≥ 1e-6; expected sample size passes iff
  |diff| ≤ 5 × √(s₁²/N₁ + s₂²/N₂).
These per-check false-failure rates (≤ 1e-6) keep the family-wise false-failure probability below 1% for the planned number of checks.

**Output.** `Rscript validate.R` prints, per gate, `PASS n/N` (or FAIL), with fail-closed version checks for R, gsDesign, rpact,
and a sha256 check of the app snapshot.

## 6. Planted defects (must make the gate FAIL; recorded)
P1: multiply one app upper bound (design B, K = 4, sfLDOF, test.type 1, look 2) by (1 + 1e-8). P2: drop one configuration from the
app output (design C first entry). P3: flip one replay rejection flag (S2, first iteration that rejects at stage 2).
Each is run against the real validator; the validator must report FAIL for the affected gate.

## 7. Original vs fixed
The same harness is run on the original allmeta engine (commit above) and the original AdaptSim engine. Original designs whose
computation exceeds 120 s wall time in node are recorded as FAIL (timeout). Features absent in the original (e.g. rpact-style SSR)
count as FAIL for their checks. Counts reported: original N_pass/N vs fixed N_pass/N per gate.

## 8. Worked example
A published trial's interim-monitoring plan (choice and citation recorded in TRACE.md); its design is computed in the fixed page,
captured by headless Edge for the figures, and the same design is computed in gsDesign as an extra check (reported, not part of N).

## Amendments
- **2026-10-21 (before any app-vs-R comparison; the only R run so far was stopped before writing output):** Gate 1b (tight
  tolerance) is restricted to test.type 1 and 4. Reason, from reading the gsDesign 3.11.0 source: for test.type 2 (`gsI`) and
  test.type 3 (the `gsBound1` call inside the `gsDType3ss` loop) gsDesign calls inner routines at the hard-coded default
  tol = 1e-6 and then checks the achieved error rates against the user tol, so any tol < 1e-6 stops with "False positive rates not
  achieved" by construction; for test.type 3 each failing attempt also runs the 100-iteration outer loop (minutes per design in R),
  making the ladder impractical in one-command validation. Gate 1a (gsDesign defaults) still covers all four test types. Designs
  of types 1/4 on which every ladder tolerance errors are excluded from 1b and listed.
