#!/usr/bin/env node
// Read-only Next.js route/method vs OpenAPI 3 audit (path parameter names normalized).
import fs from "node:fs";
import path from "node:path";
const repo = path.resolve(import.meta.dirname, "..", "..");
const apiDir = path.join(repo, "src", "app", "api");
const methods = new Set(["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS", "HEAD"]);
const spec = JSON.parse(fs.readFileSync(path.join(repo, "swagger.json"), "utf8"));
if (!String(spec.openapi ?? "").startsWith("3.")) throw Error("UNSUPPORTED_OPENAPI");
const normalize = (route) => {
  const str = route.replace(/^\/api(?=\/|$)/, "") || "/";
  return str.replace(/\{[^}]+\}|\[\[?\.\.\.[^\]]+\]\]?|\[[^\]]+\]/g, "{param}");
};
const actual = new Map();
const declared = new Map();
const visit = (dir) => {
  for (const item of fs.readdirSync(dir, { withFileTypes: true })) {
    const filename = path.join(dir, item.name);
    if (item.isDirectory()) visit(filename);
    else if (item.isFile() && item.name === "route.ts") {
      const rel = path.relative(apiDir, filename).replaceAll("\\", "/").replace(/\/route\.ts$/, "");
      const literal = "/" + rel.replace(/\[\[?\.\.\.[^\]]+\]\]?|\[([^\]]+)\]/g, (_, k) => "{" + (k || "catchall") + "}");
      const key = normalize(literal);
      const code = fs.readFileSync(filename, "utf8");
      const found = new Set();
      for (const match of code.matchAll(/export\s+(?:(?:async\s+)?function|const)\s+(GET|POST|PUT|PATCH|DELETE|OPTIONS|HEAD)\b/g)) {
        found.add(match[1]);
      }
      if (!actual.has(key)) actual.set(key, new Set());
      for (const method of found) actual.get(key).add(method);
      declared.set(literal, { structural: key, methods: [...found].sort() });
    }
  }
};
visit(apiDir);
const specMethods = new Map();
for (const [literal, operations] of Object.entries(spec.paths ?? {})) {
  const key = normalize(literal);
  if (!specMethods.has(key)) specMethods.set(key, new Set());
  for (const [method] of Object.entries(operations)) {
    const upper = method.toUpperCase();
    if (methods.has(upper)) specMethods.get(key).add(upper);
  }
}
const apiMissingDocs = [];
const specWithoutRoute = [];
let actualMethodCount = 0;
let specMethodCount = 0;
let matchedMethods = 0;
for (const [route, recorded] of actual) {
  actualMethodCount += recorded.size;
  for (const method of recorded) {
    if (specMethods.get(route)?.has(method)) matchedMethods++;
    else apiMissingDocs.push({ path: route, method });
  }
}
for (const [route, recorded] of specMethods) {
  specMethodCount += recorded.size;
  for (const method of recorded) {
    if (!actual.get(route)?.has(method)) specWithoutRoute.push({ path: route, method });
  }
}
const summary = {
  source: "static-source-comparison",
  routeFiles: declared.size,
  distinctRouteShapes: actual.size,
  openapiPaths: Object.keys(spec.paths ?? {}).length,
  actualMethods: actualMethodCount,
  openapiMethods: specMethodCount,
  documentedMatchingMethods: matchedMethods,
  undocumentedMethods: apiMissingDocs.length,
  specMethodsWithoutRoute: specWithoutRoute.length
};
const report = { summary, apiMissingDocs, specWithoutRoute };
const filename = path.join(process.env.LOCALAPPDATA ?? repo, "ConectaFlow", "B2", "openapi-parity-20261109.json");
if (fs.existsSync(filename)) throw Error("REPORT_ALREADY_EXISTS");
fs.mkdirSync(path.dirname(filename), { recursive: true });
fs.writeFileSync(filename, JSON.stringify(report, null, 2));
console.log("STATUS=TESTED;ROUTE_FILES="+summary.routeFiles+";API_METHODS="+actualMethodCount+";SPEC_PATHS="+summary.openapiPaths+";DOCUMENTED_METHODS="+matchedMethods+";API_GAPS="+apiMissingDocs.length+";SPEC_GAPS="+specWithoutRoute.length+";REPORT_PRIVATE="+filename);
