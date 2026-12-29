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

/** The block between the weather markers, with the page helpers it uses. */
export function weatherMath() {
  const m = page.match(/\/\/ ---- weather:start[^\n]*\n([\s\S]*?)\/\/ ---- weather:end/);
  if (!m) throw new Error("weather markers not found in web/index.html");
  // The page's own clamp() and smooth(), so the tests can't drift from them.
  const helpers = ["clamp", "smooth"].map(name => {
    const line = page.match(new RegExp(`^const ${name} = .*$`, "m"));
    if (!line) throw new Error(`${name}() not found in web/index.html`);
    return line[0];
  }).join("\n") + "\n";
  const body = `${helpers}${m[1]}\nreturn { WEATHER_API, WEATHER_EVERY_MS, WEATHER_STALE_MS, weatherUrl, parseWeather, weatherShade, weatherTarget };`;
  return new Function(body)();
}

/** The block between the i18n markers: the page's text tables and its language helpers (#19). */
export function i18n() {
  const m = page.match(/\/\/ ---- i18n:start[^\n]*\n([\s\S]*?)\/\/ ---- i18n:end/);
  if (!m) throw new Error("i18n markers not found in web/index.html");
  return new Function(`${m[1]}\nreturn { STRINGS, pickLang, translate };`)();
}

/** A macOS .strings file as a list of [key, value] pairs, in order (duplicates kept, so tests can find them). */
export function parseStrings(text) {
  const body = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
  const unq = s => s.replace(/\\(["\\nt])/g, (_, c) => ({ n: "\n", t: "\t" }[c] ?? c));
  const pairs = [];
  const re = /"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;/g;
  for (const m of body.matchAll(re)) pairs.push([unq(m[1]), unq(m[2])]);
  const leftover = body.replace(re, "").trim();
  if (leftover) throw new Error(`unparsed text in .strings file: ${leftover.slice(0, 80)}`);
  return pairs;
}
