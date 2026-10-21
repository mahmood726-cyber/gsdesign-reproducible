// Loads an app the way its page does, in node.
// - allmeta gsdesign page: the <script src> tags of gsdesign/index.html, in order (build-info.js, gsdesign.js), each
//   evaluated as a script with `window` bound to one shared object (the scripts publish window.AlmBuildInfo and
//   window.AlmGSDesign);
// - AdaptSim: the single inline <script> of adaptsim.html with an inert DOM stub (its UI code is not exercised); its
//   function declarations are read through a prologue (declarations are hoisted, so this does not change their code).
// Scripts are evaluated in the main realm with `new Function`, not in a vm context: in a vm context every global lookup
// (Math.exp in the integration loops) goes through the context's interceptor and the original engines ran about 18 times
// slower, which would have biased their timeouts.
"use strict";
const fs = require("fs");
const path = require("path");

function loadAllmeta(appDir) {
  const html = fs.readFileSync(path.join(appDir, "gsdesign", "index.html"), "utf8");
  const head = html.slice(0, html.indexOf("</head>"));
  const srcs = [...head.matchAll(/<script\s+src="([^"]+)"\s*><\/script>/g)].map((m) => m[1]);
  if (!srcs.length) throw new Error("no <script src> found in gsdesign/index.html");
  const win = {};
  for (const s of srcs) {
    const file = path.resolve(appDir, "gsdesign", s);
    new Function("window", "module", fs.readFileSync(file, "utf8") + "\n//# sourceURL=" + file)(win, undefined);
  }
  if (!win.AlmGSDesign) throw new Error("window.AlmGSDesign not defined after loading " + srcs.join(", "));
  return { api: win.AlmGSDesign, scripts: srcs };
}

function inertDom() {
  const el = new Proxy(function () {}, {
    get(t, k) {
      if (k === Symbol.toPrimitive) return () => "";
      if (k === "value" || k === "textContent" || k === "innerHTML") return "";
      if (k === "checked") return false;
      return el;
    },
    set() { return true; },
    apply() { return el; },
    construct() { return el; }
  });
  return el;
}

const ADAPTSIM_FUNCS = ["computeBoundaries", "getSpendingFunction", "buildWorkerCode", "alphaSpendOBF", "alphaSpendPocock",
  "alphaSpendLanDeMets", "alphaSpendHSD", "normalCDF", "normalQuantile"];

function loadAdaptSim(htmlFile) {
  const html = fs.readFileSync(htmlFile, "utf8");
  const i = html.indexOf("<script>"), j = html.indexOf("</script>", i);
  if (i < 0 || j < 0) throw new Error("inline script not found in " + htmlFile);
  const code = html.slice(i + 8, j);
  const fn = {}, dom = inertDom(), noop = () => 0;
  const prologue = "__fn__." + ADAPTSIM_FUNCS.map((f) => f + " = " + f).join("; __fn__.") + ";\n";
  let uiError = null;
  try {
    new Function("__fn__", "document", "navigator", "localStorage", "location", "window", "self", "setTimeout", "requestAnimationFrame",
      "Blob", "URL", "Worker", "addEventListener", prologue + code)(fn, dom, dom, dom, dom, dom, dom, noop, noop, function () {}, dom,
      function () { return dom; }, noop);
  } catch (e) { uiError = String((e && e.message) || e); }
  for (const f of ADAPTSIM_FUNCS) if (typeof fn[f] !== "function") throw new Error("AdaptSim function " + f + " not defined (" + uiError + ")");
  // the Monte Carlo worker: the string AdaptSim posts to its Web Worker, run with a stub `self`
  function runWorker(cfg) {
    let result = null;
    const self = { postMessage: (m) => { if (m.type === "done") result = m.results; } };
    new Function("self", fn.buildWorkerCode())(self);
    self.onmessage({ data: cfg });
    return result;
  }
  return { fn, runWorker, uiError };
}

module.exports = { loadAllmeta, loadAdaptSim };
