// Loads the pieces of web/index.html that the tests need, without a browser.
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../..", import.meta.url));
export const page = readFileSync(root + "web/index.html", "utf8");
export const catalogSwift = readFileSync(root + "mac/Shared/Catalog.swift", "utf8");

/** The block between the sun-math markers, run on its own. */
export function sunMath() {
  const m = page.match(/\/\/ ---- sun-math:start[^\n]*\n([\s\S]*?)\/\/ ---- sun-math:end/);
  if (!m) throw new Error("sun-math markers not found in web/index.html");
  const body = `const rad = Math.PI / 180;\n${m[1]}\nreturn { sunPosition, partsIn, offsetMin, msFromLocal, sunDay };`;
  return new Function(body)();
}
