// Auxiliary numbers quoted in the paper (not part of the gated counts):
//  1. largest absolute error of AdaptSim's normal CDF (A&S 26.2.17 polynomial) on z in [-8, 8] (step 0.001), against the
//     corrected engine's tail-accurate pnorm;
//  2. wall time of the corrected engine for K = 10 equally spaced looks, test types 1-4 (O'Brien-Fleming-type spending),
//     median of 5 runs;
//  3. the worked-example simulation shown in Figure 2 (same inputs as the page's #hash in figures/capture.ps1).
// usage: node analysis/extras.js <work dir>
"use strict";
const fs = require("fs");
const path = require("path");
const { loadAllmeta, loadAdaptSim } = require("../harness/load.js");
const work = process.argv[2];
const G = loadAllmeta("app/fixed").api;
const A = loadAdaptSim("app/adaptsim/adaptsim.html").fn;
let maxErr = 0, at = 0;
for (let i = -8000; i <= 8000; i++) {
  const z = i / 1000, e = Math.abs(A.normalCDF(z) - G.pnormLower(z));
  if (e > maxErr) { maxErr = e; at = z; }
}
const timing10 = [1, 2, 3, 4].map((tt) => {
  const ts = [];
  for (let r = 0; r < 5; r++) {
    const t0 = process.hrtime.bigint();
    G.design({ testType: tt, k: 10, alpha: 0.025, beta: 0.1, sfu: { family: "LDOF" }, sfl: { family: "LDOF" } });
    ts.push(Number(process.hrtime.bigint() - t0) / 1e6);
  }
  ts.sort((a, b) => a - b);
  return { testType: tt, median_ms: ts[2] };
});
const d = G.design({ testType: 1, timing: [0.25, 0.5, 0.75, 1], alpha: 0.025, beta: 0.2, sfu: { family: "LDOF" } });
const sim = G.simulateMeans(Object.assign(G.simDesignFrom(d), { method: "inverseNormal" }), {
  alternative: [0, 0.013125, 0.0175], stDev: 0.2398, plannedSubjects: d.timing.map((t) => 6000 * t),
  conditionalPower: NaN, minNumberOfSubjectsPerStage: [NaN, 1500, 1500, 1500], maxNumberOfSubjectsPerStage: [NaN, 3000, 3000, 3000],
  thetaH1: NaN, maxNumberOfIterations: 100000, seed: 20261021 });
const out = { adaptsim_normalCDF_max_abs_error: maxErr, at_z: at, k10_design_ms: timing10,
  worked_example_sim: sim.map((r) => ({ alternative: r.alternative, overallReject: r.overallReject, earlyStop: r.earlyStop,
    expectedNumberOfSubjects: r.expectedNumberOfSubjects, rejectPerStage: r.rejectPerStage })) };
fs.writeFileSync(path.join(work, "extras.json"), JSON.stringify(out, null, 1));
console.log(`EXTRAS: AdaptSim normalCDF max |error| ${maxErr.toExponential(2)} at z=${at}; K=10 design ms ${timing10.map((t) => t.median_ms.toFixed(0)).join("/")}`);
