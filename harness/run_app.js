// Runs one app variant on the pre-registered corpus and writes its outputs.
// usage: node harness/run_app.js <variant: fixed|original|adaptsim> <app path> <work dir> [--only=gate1|gate2|gate3]
//   fixed / original : allmeta snapshot directory (contains gsdesign/ and shared/)
//   adaptsim         : path to adaptsim.html
// Reads corpus/corpus.json and, from <work dir>, ref_gsdesign.json (tolerances used per design), ref_rpact.json and
// replay_<S>.csv.gz. Writes <work dir>/app_<variant>.json and, for the replay gate, <work dir>/app_<variant>_replay_<S>.csv.gz.
// Original variants compute each design in a worker thread with a 120 s wall-time limit (PREREG.md section 7).
"use strict";
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");
const { Worker, isMainThread, parentPort, workerData } = require("worker_threads");
const { loadAllmeta, loadAdaptSim } = require("./load.js");

const OLDNAME = { LDOF: "obf", LDPocock: "pocock", Power: "landemets", HSD: "hsd" };
const RPACT_FAMILY = { asOF: { family: "LDOF" }, asP: { family: "LDPocock" }, asKD: { family: "Power", param: 3 }, asHSD: { family: "HSD", param: -4 } };
const diff = (v) => v.map((x, i) => (i ? x - v[i - 1] : x));
const famParam = (f, def) => (f.param == null ? def : f.param);

// ---------- one design (gate 1) ----------
function designFixed(G, d, tol) {
  const x = G.design({ testType: d.test_type, alpha: d.alpha, beta: d.beta, timing: d.timing, tol: tol, nFix: d.n_fix || 1,
    delta: d.delta || 0, sfu: { family: d.sfu.family, param: famParam(d.sfu, -4) }, sfl: { family: d.sfl.family, param: famParam(d.sfl, -2) } });
  const r = { status: "ok", n_I: x.nI, upper_bound: x.upper.bound, upper_spend: x.upper.spend, upper_prob0: x.upper.prob[0],
    upper_prob1: x.upper.prob[1], en: x.en, nominal_p: x.upper.bound.map((b) => G.pnormUpper(b)), delta: x.delta, n_fix: x.nFix };
  if (x.lower) Object.assign(r, { lower_bound: x.lower.bound, lower_spend: x.lower.spend, lower_prob0: x.lower.prob[0], lower_prob1: x.lower.prob[1] });
  return r;
}
function designOriginal(G, d) {
  const two = d.test_type === 2;
  const rows = G.boundaries({ alpha: two ? 2 * d.alpha : d.alpha, infoFracs: d.timing, spend: OLDNAME[d.sfu.family], param: famParam(d.sfu, -4),
    twoSided: two, futility: d.test_type >= 3 ? "betaspend" : "none", futSpend: OLDNAME[d.sfl.family], futParam: famParam(d.sfl, -2), beta: d.beta });
  const r = { status: "ok", upper_bound: rows.map((x) => x.z_eff), nominal_p: rows.map((x) => (two ? x.nomP_eff / 2 : x.nomP_eff)),
    upper_spend: diff(rows.map((x) => (two ? x.cumAlpha / 2 : x.cumAlpha))) };
  if (two) r.lower_bound = rows.map((x) => -x.z_eff);
  if (d.test_type >= 3) r.lower_bound = rows.map((x) => x.z_fut);
  return r;
}
function designAdaptSim(A, d) {
  const F = A.fn, two = d.test_type === 2;
  const sf = F.getSpendingFunction(OLDNAME[d.sfu.family], famParam(d.sfu, -4));
  const fut = d.test_type === 3 ? "binding" : d.test_type === 4 ? "nonbinding" : "none";
  const fsf = fut !== "none" ? F.getSpendingFunction(OLDNAME[d.sfl.family], famParam(d.sfl, -2)) : null;
  const rows = F.computeBoundaries(two ? 2 * d.alpha : d.alpha, d.timing, sf, two, fut, fsf, d.beta);
  const r = { status: "ok", upper_bound: rows.map((x) => x.z_eff), nominal_p: rows.map((x) => (two ? x.nomP_eff / 2 : x.nomP_eff)),
    upper_spend: diff(rows.map((x) => (two ? x.cumAlpha / 2 : x.cumAlpha))) };
  if (two) r.lower_bound = rows.map((x) => -x.z_eff);
  if (d.test_type >= 3) { r.lower_bound = rows.map((x) => x.z_fut); r.lower_spend = diff(rows.map((x) => x.cumBeta)); }
  return r;
}
function spendingSet(variant, app, a) {
  return a.t.map((t) => {
    if (variant === "fixed") return app.sf[a.family](a.alpha, t, a.family === "LDOF" ? a.param : famParam(a, 1));
    if (variant === "original") {
      const s = app.spend[OLDNAME[a.family]];
      return s(t, a.alpha, famParam(a, 1));
    }
    const fn = { LDOF: "alphaSpendOBF", LDPocock: "alphaSpendPocock", Power: "alphaSpendLanDeMets", HSD: "alphaSpendHSD" }[a.family];
    return app.fn[fn](t, a.alpha, famParam(a, 1));
  });
}
function load(variant, appPath) {
  return variant === "adaptsim" ? loadAdaptSim(appPath) : loadAllmeta(appPath).api;
}

function runWorker(variant, appPath, d, ms) {
  return new Promise((resolve) => {
    const t0 = Date.now();
    const w = new Worker(__filename, { workerData: { variant, appPath, d } });
    const timer = setTimeout(() => { w.terminate(); resolve({ status: "timeout", seconds: ms / 1000 }); }, ms);
    w.on("message", (m) => { clearTimeout(timer); m.seconds = (Date.now() - t0) / 1000; w.terminate(); resolve(m); });
    w.on("error", (e) => { clearTimeout(timer); resolve({ status: "error", message: String(e.message || e) }); });
  });
}

// ---------- simulation helpers ----------
function readReplay(file) {
  const lines = zlib.gunzipSync(fs.readFileSync(file)).toString("utf8").split("\n").filter((l) => l.length);
  const head = lines[0].split(","), rows = [];
  for (let i = 1; i < lines.length; i++) {
    const v = lines[i].split(","), o = {};
    head.forEach((h, j) => { o[h] = v[j] === "NA" ? NaN : Number(v[j]); });
    rows.push(o);
  }
  return rows;
}
const num = (v) => (v == null ? NaN : v);
function simOpts(s, alt, iters, seed) {
  const o = { alternative: alt, stDev: s.stDev, plannedSubjects: s.plannedSubjects, maxNumberOfIterations: iters, seed: seed };
  if (s.ssr && s.ssr !== "none") {
    Object.assign(o, { conditionalPower: s.conditionalPower, minNumberOfSubjectsPerStage: s.minN.map(num),
      maxNumberOfSubjectsPerStage: s.maxN.map(num), ssrStages: s.ssr });
    if (s.thetaH1 != null) o.thetaH1 = s.thetaH1;
    if (s.stDevH1 != null) o.stDevH1 = s.stDevH1;
  }
  return o;
}
function asArr(v) { return Array.isArray(v) ? v : [v]; }
function rpDesign(rd) {
  return { kMax: rd.kMax, informationRates: asArr(rd.informationRates), criticalValues: asArr(rd.criticalValues),
    futilityBounds: rd.futilityBounds == null ? [] : asArr(rd.futilityBounds).map(num), method: rd.method };
}

async function main() {
  const [variant, appPathArg, work] = process.argv.slice(2);
  const only = (process.argv.find((a) => a.startsWith("--only=")) || "").slice(7);
  const appPath = path.resolve(appPathArg);
  const corpus = JSON.parse(fs.readFileSync("corpus/corpus.json", "utf8"));
  const refG = JSON.parse(fs.readFileSync(path.join(work, "ref_gsdesign.json"), "utf8"));
  const refR = fs.existsSync(path.join(work, "ref_rpact.json")) ? JSON.parse(fs.readFileSync(path.join(work, "ref_rpact.json"), "utf8")) : null;
  const app = load(variant, appPath);
  const out = { variant, appPath: path.basename(appPath), A: [], designs: [], G: [], S: [] };
  const t0 = Date.now();

  if (!only || only === "gate1") {
    for (const a of corpus.A) out.A.push({ id: a.id, spend: spendingSet(variant, app, a) });
    const tightTol = Object.fromEntries(refG.designs.map((x) => [x.id, x.tight && x.tight.status === "ok" ? x.tight.tol : null]));
    if (variant !== "fixed") {
      // original engines: two designs at a time, each in its own worker with a 120 s wall-time limit
      const recs = corpus.designs.map((d) => ({ id: d.id }));
      let next = 0;
      async function lane() {
        while (next < corpus.designs.length) {
          const i = next++, d = corpus.designs[i];
          recs[i].default = await runWorker(variant, appPath, d, 120000);
          process.stderr.write(`${d.id} ${recs[i].default.status} ${recs[i].default.seconds}\n`);
        }
      }
      await Promise.all([lane(), lane()]);
      // A timeout under two parallel workers is retried once alone, so CPU contention cannot cause it. The original
      // engines run a fixed number of bisection steps, so their run time depends only on K, sidedness and futility;
      // once one design of such a class has timed out alone, the others of that class are not re-run.
      const confirmed = {};
      for (let i = 0; i < recs.length; i++) {
        if (recs[i].default.status !== "timeout") continue;
        const d = corpus.designs[i], cls = `K${d.k}|${d.test_type === 2 ? "two" : "one"}|${d.test_type >= 3 ? "fut" : "nofut"}`;
        const first = recs[i].default;
        if (confirmed[cls]) { recs[i].default = Object.assign({}, first, { class_confirmed_alone_by: confirmed[cls] }); continue; }
        recs[i].default = await runWorker(variant, appPath, d, 120000);
        recs[i].default.first_attempt = first.status;
        if (recs[i].default.status === "timeout") confirmed[cls] = d.id;
        process.stderr.write(`${recs[i].id} retry ${recs[i].default.status} ${recs[i].default.seconds}\n`);
      }
      out.designs = recs;
    }
    for (const d of variant === "fixed" ? corpus.designs : []) {
      const rec = { id: d.id };
      if (variant === "fixed") {
        const t1 = Date.now();
        try { rec.default = designFixed(app, d, 1e-6); } catch (e) { rec.default = { status: "error", message: String(e.message || e) }; }
        rec.default.seconds = (Date.now() - t1) / 1000;
        const tt = tightTol[d.id];
        if (tt != null) {
          try { rec.tight = designFixed(app, d, tt); rec.tight.tol = tt; } catch (e) { rec.tight = { status: "error", message: String(e.message || e), tol: tt }; }
        }
      } else {
        rec.default = await runWorker(variant, appPath, d, 120000);
        process.stderr.write(`${d.id} ${rec.default.status} ${rec.default.seconds}\n`);
      }
      out.designs.push(rec);
    }
  }

  if ((!only || only === "gate3") && refR) {
    const N = corpus.mc_iterations, seed = corpus.seeds.app_mc;
    corpus.G.forEach((g, gi) => {
      const K = g.kMax, timing = g.plannedSubjects.map((n) => n / g.plannedSubjects[K - 1]);
      const fam = RPACT_FAMILY[g.typeOfDesign];
      if (variant === "fixed") {
        const d = app.design({ testType: 1, alpha: 0.025, beta: 0.2, timing: timing, sfu: fam });
        const dsg = { kMax: K, informationRates: timing, criticalValues: d.upper.bound,
          futilityBounds: timing.slice(0, K - 1).map(() => (g.futility ? 0 : NaN)), method: "groupSequential" };
        out.G.push({ id: g.id, results: app.simulateMeans(dsg, simOpts(g, g.alternative, N, seed + 101 * gi)) });
      } else if (variant === "adaptsim") {
        const F = app.fn, sf = F.getSpendingFunction(OLDNAME[fam.family], fam.param == null ? 3 : fam.param);
        const zEff = F.computeBoundaries(0.025, timing, sf, false, "none", null, 0.2).map((x) => x.z_eff);
        const zFut = timing.map((t, k) => (g.futility && k < K - 1 ? 0 : -100));
        const nMax = g.plannedSubjects[K - 1];
        const thetas = g.alternative.map((alt) => (alt * Math.sqrt(nMax)) / (2 * g.stDev));
        const res = app.runWorker({ nSim: N, K, infoFracs: timing, zEff, zFut, scenarios: thetas, twoSided: false, seed: seed + 101 * gi, maxN: nMax });
        out.G.push({ id: g.id, results: res.map((r, j) => ({ alternative: g.alternative[j], overallReject: r.power,
          rejectPerStage: r.stopProbs.map((s) => s.probEff), futilityPerStage: r.stopProbs.slice(0, K - 1).map((s) => s.probFut),
          expectedNumberOfSubjects: r.asn, counts: { N, reject: r.stopProbs.map((s) => Math.round(s.probEff * N)),
            futility: r.stopProbs.slice(0, K - 1).map((s) => Math.round(s.probFut * N)), overallReject: Math.round(r.power * N),
            futilityStop: r.stopProbs.slice(0, K - 1).reduce((t, s) => t + Math.round(s.probFut * N), 0) } })) });
      }
    });
  }

  if (refR && variant === "fixed") {
    for (const s of corpus.S) {
      const rs = refR.S.find((x) => x.id === s.id), K = s.kMax;
      const rdes = rpDesign(rs.design);
      if (!only || only === "gate2") {
        // replay: rpact stage statistics through the app's stage logic
        const rows = readReplay(path.join(work, `replay_${s.id}.csv.gz`));
        const lines = ["alternative,iteration,stage,subjects,cumSubjects,stageZ,testStatistic,effectEstimate,conditionalPowerAchieved,reject,futility,trialStop"];
        const summaries = [];
        for (const alt of s.alternative) {
          const byIt = new Map();
          for (const r of rows) if (r.alternative === alt) { if (!byIt.has(r.iteration)) byIt.set(r.iteration, []); byIt.get(r.iteration).push(r); }
          const its = [...byIt.keys()].sort((a, b) => a - b);
          const stageZ = its.map((it) => byIt.get(it).sort((a, b) => a.stage - b.stage).map((r) => r.stageZ));
          const rep = app.replayMeans(rdes, simOpts(s, [alt], 0, 0), alt, stageZ);
          rep.rows.forEach((trial, i) => trial.forEach((r) => lines.push([alt, its[i], r.stage, r.subjects, r.cumSubjects, r.stageZ, r.testStatistic,
            r.effectEstimate, r.conditionalPowerAchieved, +r.reject, +r.futility, +r.trialStop].map((v) => (typeof v === "number" && isNaN(v) ? "NA" : v)).join(","))));
          summaries.push(rep.summary);
        }
        fs.writeFileSync(path.join(work, `app_${variant}_replay_${s.id}.csv.gz`), zlib.gzipSync(lines.join("\n") + "\n"));
        out.S.push({ id: s.id, replay_summary: summaries });
      }
      if (!only || only === "gate3") {
        // Monte Carlo with the app's own random numbers; rpact critical values only where the design type is not an app family
        let dsg = rdes;
        if (RPACT_FAMILY[s.typeOfDesign]) {
          const timing = s.plannedSubjects.map((n) => n / s.plannedSubjects[K - 1]);
          const d = app.design({ testType: 1, alpha: 0.025, beta: 0.2, timing, sfu: RPACT_FAMILY[s.typeOfDesign] });
          dsg = Object.assign({}, rdes, { criticalValues: d.upper.bound, informationRates: timing });
        }
        const rec = out.S.find((x) => x.id === s.id) || (out.S.push({ id: s.id }), out.S[out.S.length - 1]);
        rec.mc = app.simulateMeans(dsg, simOpts(s, s.alternative, corpus.mc_iterations, corpus.seeds.app_mc + 1000 * Number(s.id.slice(1))));
        rec.mc_rpact_critical_values = !RPACT_FAMILY[s.typeOfDesign];
      }
    }
  } else if (refR && variant === "adaptsim" && (!only || only === "gate3")) {
    // AdaptSim has no replay and no rpact-type re-estimation; only S1 and S6 (no re-estimation) can be simulated
    for (const s of corpus.S.filter((x) => x.ssr === "none")) {
      const rs = refR.S.find((x) => x.id === s.id), K = s.kMax, nMax = s.plannedSubjects[K - 1];
      const timing = s.plannedSubjects.map((n) => n / nMax);
      let zEff = asArr(rs.design.criticalValues);
      if (RPACT_FAMILY[s.typeOfDesign]) {
        const fam = RPACT_FAMILY[s.typeOfDesign], F = app.fn;
        zEff = F.computeBoundaries(0.025, timing, F.getSpendingFunction(OLDNAME[fam.family], fam.param == null ? 3 : fam.param), false, "none", null, 0.2).map((x) => x.z_eff);
      }
      const fb = rs.design.futilityBounds == null ? [] : asArr(rs.design.futilityBounds);
      const zFut = timing.map((t, k) => (k < K - 1 && fb[k] != null && fb[k] > -6 ? fb[k] : -100));
      const N = corpus.mc_iterations;
      const res = app.runWorker({ nSim: N, K, infoFracs: timing, zEff, zFut, scenarios: s.alternative.map((a) => (a * Math.sqrt(nMax)) / (2 * s.stDev)),
        twoSided: false, seed: corpus.seeds.app_mc + 1000 * Number(s.id.slice(1)), maxN: nMax });
      out.S.push({ id: s.id, mc: res.map((r, j) => ({ alternative: s.alternative[j], overallReject: r.power,
        rejectPerStage: r.stopProbs.map((q) => q.probEff), futilityPerStage: r.stopProbs.slice(0, K - 1).map((q) => q.probFut),
        expectedNumberOfSubjects: r.asn, counts: { N, reject: r.stopProbs.map((q) => Math.round(q.probEff * N)),
          futility: r.stopProbs.slice(0, K - 1).map((q) => Math.round(q.probFut * N)), overallReject: Math.round(r.power * N),
          futilityStop: r.stopProbs.slice(0, K - 1).reduce((t, q) => t + Math.round(q.probFut * N), 0) } })) });
    }
  }
  out.seconds = (Date.now() - t0) / 1000;
  const file = path.join(work, `app_${variant}${only ? "_" + only : ""}.json`);
  fs.writeFileSync(file, JSON.stringify(out));
  console.log(`APP ${variant}: A=${out.A.length} designs=${out.designs.length} G=${out.G.length} S=${out.S.length} (${out.seconds.toFixed(1)} s) -> ${file}`);
}

if (!isMainThread) {
  // worker: one original-variant design
  const { variant, appPath, d } = workerData;
  const app = load(variant, appPath);
  let r;
  try { r = variant === "adaptsim" ? designAdaptSim(app, d) : designOriginal(app, d); }
  catch (e) { r = { status: "error", message: String(e.message || e) }; }
  parentPort.postMessage(r);
} else {
  main().catch((e) => { console.error(e); process.exit(1); });
}
