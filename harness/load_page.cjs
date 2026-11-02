// Load the rob page's own external scripts the way the page loads them:
// every <script src="..."> tag of rob/index.html, in document order, resolved
// relative to the page, executed in one context whose global has `window`.
// The page's inline UI script is not executed (it only renders DOM and calls
// window.RobCore; it does not change the engine).
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");

function loadPage(appDir, opts) {
  opts = opts || {};
  const pagePath = path.join(appDir, "rob", "index.html");
  const html = fs.readFileSync(pagePath, "utf8");
  const srcs = [];
  const re = /<script\b[^>]*\bsrc\s*=\s*["']([^"']+)["'][^>]*>/gi;
  let m;
  while ((m = re.exec(html))) srcs.push(m[1]);
  if (!srcs.length) throw new Error("no <script src> tags in " + pagePath);
  const sandbox = { console: console };
  sandbox.window = sandbox;
  sandbox.globalThis = sandbox;
  const ctx = vm.createContext(sandbox);
  const loaded = [];
  for (const s of srcs) {
    const file = path.resolve(path.dirname(pagePath), s);
    let code = fs.readFileSync(file, "utf8");
    if (opts.patch && opts.patch[path.basename(file)]) code = opts.patch[path.basename(file)](code);
    vm.runInContext(code, ctx, { filename: file });
    loaded.push(s);
  }
  if (!sandbox.RobCore) throw new Error("page scripts did not define window.RobCore");
  return { RobCore: sandbox.RobCore, scripts: loaded };
}

module.exports = { loadPage };
