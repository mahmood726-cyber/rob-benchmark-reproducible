// Re-run the rob page's engine over the frozen RoBBR corpora.
//   node harness/predict.cjs <outDir> [--app app/fixed] [--h2h file] [--full file] [--d5-constant]
// Writes predictions_h2h.json, predictions_full.json, node_metrics.json, d5_check.json.
"use strict";
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");
const { loadPage } = require("./load_page.cjs");

const ROOT = path.resolve(__dirname, "..");
const outDir = path.resolve(process.argv[2] || path.join(ROOT, "results", "original"));
const D5_CONSTANT = process.argv.includes("--d5-constant");   // planted defect PD4 only
const corpusArg = (name, def) => { const i = process.argv.indexOf(name); return i >= 0 ? path.resolve(process.argv[i + 1]) : def; };
const H2H = corpusArg("--h2h", path.join(ROOT, "corpus", "Main_task_Cochrane_test_RobotReviewer_subset.json.gz"));
const FULL = corpusArg("--full", path.join(ROOT, "corpus", "Main_task_Cochrane_test.json.gz"));
const APP = corpusArg("--app", path.join(ROOT, "app", "original"));   // app/original or app/fixed

function patchD5(code) {
  const a = code.indexOf('id: "D5", name: "Selection of the reported result"');
  if (a < 0) throw new Error("PD4: D5 block not found");
  const j = code.indexOf("judge: function (a) {", a);
  if (j < 0) throw new Error("PD4: D5 judge not found");
  const k = j + "judge: function (a) {".length;
  return code.slice(0, k) + ' return "some";' + code.slice(k);
}

const page = loadPage(APP, D5_CONSTANT ? { patch: { "rob-core.js": patchD5 } } : {});
const RC = page.RobCore;
// benchmark route: the same file through require() (as benchmark/run_rob_benchmark.mjs does)
const RCreq = require(path.join(APP, "shared", "rob-core.js"));

function readCorpus(f) {
  const buf = fs.readFileSync(f);
  const txt = (f.endsWith(".gz") ? zlib.gunzipSync(buf) : buf).toString("utf8");
  const p = JSON.parse(txt);
  return Array.isArray(p) ? p : Object.values(p);
}

const RR_DOMS = ["allocation", "detection", "performance", "sequence"];
const ALL_DOMS = ["sequence", "allocation", "performance", "detection", "attrition", "reporting"];
const LABELS = ["low", "high", "unclear"];

function predictAll(recs) {
  return recs.map((r, i) => {
    const dom = RC.canonicalDomain(r.bias);
    const p = RC.predict(r.full_paper, r.bias);
    const q = RCreq.predict(r.full_paper, r.bias);
    return { i: i, paper_doi: r.paper_doi, bias: r.bias, domain: dom, gold: r.label,
             full_paper_chars: typeof r.full_paper === "string" ? r.full_paper.length : 0,
             pred: p.judgment, pred_require: q.judgment, confidence: p.confidence, cue: p.cue };
  });
}

function binary(rows) {
  let tp = 0, fp = 0, tn = 0, fn = 0;
  for (const r of rows) {
    const g = r.gold === "low", p = r.pred === "low";
    if (g && p) tp++; else if (!g && p) fp++; else if (!g && !p) tn++; else fn++;
  }
  const n = rows.length, d = (a, b) => (a + b === 0 ? 0 : a / (a + b)), f = (p, r) => (p + r === 0 ? 0 : 2 * p * r / (p + r));
  const precLow = d(tp, fp), recLow = d(tp, fn), precNon = d(tn, fn), recNon = d(tn, fp);
  const f1Low = f(precLow, recLow), f1Non = f(precNon, recNon);
  const acc = (tp + tn) / n, pg = (tp + fn) / n, pp = (tp + fp) / n, pe = pg * pp + (1 - pg) * (1 - pp);
  return { n, tp, fp, tn, fn, accuracy: acc, sensitivity_low: recLow, specificity_low: recNon,
           precision_low: precLow, precision_nonlow: precNon, f1_low: f1Low, f1_nonlow: f1Non,
           macroF1: (f1Low + f1Non) / 2, kappa: pe === 1 ? null : (acc - pe) / (1 - pe) };
}
function threeWay(rows) {
  const cls = ["low", "some", "high"], m = (x) => (x === "unclear" ? "some" : x);
  const cm = [[0, 0, 0], [0, 0, 0], [0, 0, 0]];
  for (const r of rows) cm[cls.indexOf(m(r.gold))][cls.indexOf(m(r.pred))]++;
  const n = rows.length; let ok = 0, pe = 0;
  for (let i = 0; i < 3; i++) ok += cm[i][i];
  for (let i = 0; i < 3; i++) pe += ((cm[i][0] + cm[i][1] + cm[i][2]) / n) * ((cm[0][i] + cm[1][i] + cm[2][i]) / n);
  return { acc3way: ok / n, kappa3way: pe === 1 ? null : (ok / n - pe) / (1 - pe) };
}
function metrics(preds, doms, three) {
  const per = {}; let s = 0;
  for (const d of doms) {
    const rows = preds.filter((r) => r.domain === d && LABELS.includes(r.gold));
    per[d] = binary(rows);
    if (three) Object.assign(per[d], threeWay(rows));
    s += per[d].macroF1;
  }
  return { perDomain: per, avgMacroF1: s / doms.length };
}

// ---- D5 check (G7) --------------------------------------------------------
const SQ = ["Y", "PY", "PN", "N", "NI"];
function judgeSets() {
  const out = {};
  for (const d of RC.ROB2_DOMAINS) {
    const seen = {};
    const rec = (k, a) => { if (k === d.q.length) { const v = d.judge(a); seen[v] = (seen[v] || 0) + 1; return; }
      for (const s of SQ) { a[d.q[k]] = s; rec(k + 1, a); } };
    rec(0, {});
    out[d.id] = { questions: d.q, combinations: Math.pow(5, d.q.length), verdict_counts: seen };
  }
  return out;
}
// synthetic controls: one sentence per RoB-1 domain side (namespace __control_*, never in a denominator)
const CTRL = {
  sequence: { low: "Allocation used a table of random numbers.", high: "Patients were assigned by an odd or even rule." },
  allocation: { low: "Opaque sealed envelopes were used.", high: "An open allocation schedule was used." },
  performance: { low: "Participants were blinded.", high: "There was no blinding of participants." },
  detection: { low: "Outcome assessors were blinded.", high: "Outcome assessors were aware of allocation." },
  attrition: { low: "Analysis was by intention-to-treat.", high: "There was differential dropout." },
  reporting: { low: "The trial was registered as NCT01234567.", high: "The primary outcome was changed during the trial." },
};
function controls() {
  const self = [];
  for (const d of ALL_DOMS) for (const side of ["low", "high"]) {
    const txt = CTRL[d][side];
    const got = {}; for (const e of ALL_DOMS) got[e] = RC.scoreDomain(txt, RC.DOMAINS[e]).judgment;
    const want = {}; for (const e of ALL_DOMS) want[e] = e === d ? side : "unclear";
    self.push({ id: "__control_" + d + "_" + side, text: txt, ok: ALL_DOMS.every((e) => got[e] === want[e]), got: got });
  }
  const reach = { D1: {}, D2: {}, D3: {}, D4: {}, D5: {} };
  const choice = ["low", "high", "none"]; let grid = 0;
  const rec = (k, parts) => {
    if (k === ALL_DOMS.length) {
      grid++; const v = RC.suggestRoB2(parts.join(" ")).verdicts;
      for (const id of Object.keys(reach)) reach[id][v[id]] = (reach[id][v[id]] || 0) + 1; return;
    }
    for (const c of choice) rec(k + 1, c === "none" ? parts : parts.concat([CTRL[ALL_DOMS[k]][c]]));
  };
  rec(0, []);
  return { selfchecks: self, grid_texts: grid, prefill_reachable: reach };
}

const h2h = readCorpus(H2H), full = readCorpus(FULL);
const pH = predictAll(h2h), pF = predictAll(full);
const seenDoi = new Set(), d5obs = {}, allObs = { D1: {}, D2: {}, D3: {}, D4: {}, D5: {}, overall: {} };
for (const r of full) {
  if (seenDoi.has(r.paper_doi)) continue; seenDoi.add(r.paper_doi);
  const v = RC.suggestRoB2(r.full_paper || "").verdicts;
  for (const id of Object.keys(allObs)) allObs[id][v[id]] = (allObs[id][v[id]] || 0) + 1;
}
const d5 = { engine_patched_d5_constant: D5_CONSTANT, judge_enumeration: judgeSets(),
             observed_on_full_test_papers: { papers: seenDoi.size, verdict_counts: allObs }, controls: controls() };

fs.mkdirSync(outDir, { recursive: true });
const w = (f, o) => fs.writeFileSync(path.join(outDir, f), JSON.stringify(o, null, 1) + "\n");
w("predictions_h2h.json", pH);
w("predictions_full.json", pF);
w("node_metrics.json", { engine: RC.VERSION, page_scripts: page.scripts, node: process.version,
  h2h: metrics(pH, RR_DOMS, false), full: metrics(pF, ALL_DOMS, true) });
w("d5_check.json", d5);
console.log("predict.cjs: h2h " + pH.length + " records, full " + pF.length + " records -> " + outDir);
