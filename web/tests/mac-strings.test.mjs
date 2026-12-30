// The Mac app's text in English and Spanish (#19). Runs on Linux: it reads the Swift code and
// the .strings files, so a missing or broken translation shows up before any Mac is involved.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { catalogSwift, i18n, parseStrings } from "./load.mjs";

const root = fileURLToPath(new URL("../..", import.meta.url));
const read = path => readFileSync(root + path, "utf8");
const swiftFiles = ["mac/Screensun", "mac/Shared", "mac/Saver"].flatMap(dir =>
  readdirSync(root + dir).filter(f => f.endsWith(".swift")).map(f => `${dir}/${f}`));
const swift = Object.fromEntries(swiftFiles.map(f => [f, read(f)]));

const es = parseStrings(read("mac/Shared/es.lproj/Localizable.strings"));
const esMap = new Map(es);
const specifiers = s => [...s.matchAll(/%(?:\d+\$)?(@|lld|d|f)/g)].map(m => m[1]).sort();
// A key as Swift builds it: each \(…) becomes one placeholder, whatever its type.
const normal = s => s.replace(/%(?:\d+\$)?(?:@|lld|d|f)/g, "%_");

// Every L10n.text("…") in the Swift code, with \(…) turned into a placeholder.
function swiftKeys() {
  const keys = [];
  for (const [file, text] of Object.entries(swift)) {
    for (const m of text.matchAll(/L10n\.text\("((?:[^"\\]|\\.)*)"\)/g)) {
      let key = "", s = m[1];
      for (let i = 0; i < s.length; i++) {
        if (s[i] === "\\" && s[i + 1] === "(") {
          let depth = 0, j = i + 1;
          for (; j < s.length; j++) { if (s[j] === "(") depth++; else if (s[j] === ")" && --depth === 0) break; }
          key += "%_"; i = j;
        } else if (s[i] === "\\" && s[i + 1] === "n") { key += "\n"; i++; }
        else key += s[i];
      }
      keys.push({ file, key });
    }
  }
  return keys;
}

test("the Spanish file has no duplicate keys, and keeps every placeholder", () => {
  const seen = new Set();
  for (const [k, v] of es) {
    assert.ok(!seen.has(k), `duplicate key: ${k}`); seen.add(k);
    assert.deepEqual(specifiers(v), specifiers(k), k);
    assert.ok(v.trim(), `empty translation: ${k}`);
  }
});

test("every sentence in the Swift code has a Spanish translation", () => {
  const keys = swiftKeys();
  assert.ok(keys.length >= 40, `${keys.length} keys`);
  const known = new Set(es.map(([k]) => normal(k)));
  const missing = keys.filter(({ key }) => !known.has(key)).map(({ file, key }) => `${file}: ${key}`);
  assert.deepEqual(missing, []);
});

test("every scene, and every city whose name changes, has a Spanish name that matches the web page", () => {
  const { STRINGS } = i18n();
  const scenes = [...catalogSwift.matchAll(/SceneInfo\(id:\s*"([^"]+)",\s*name:\s*"([^"]+)"\)/g)];
  assert.ok(scenes.length >= 5);
  for (const [, id, name] of scenes) assert.equal(esMap.get(name), STRINGS.es["scene." + id], name);
  const page = read("web/index.html");
  const block = page.slice(page.indexOf("const PLACES = ["), page.indexOf("].map", page.indexOf("const PLACES = [")));
  for (const [, id, name] of block.matchAll(/\["([a-z]+)",\s*"([^"]+)"/g)) {
    const spanish = STRINGS.es["city." + id];
    assert.equal(esMap.get(name) ?? name, spanish, name);
  }
});

test("no translation is left unused", () => {
  const used = new Set(swiftKeys().map(({ key }) => key));
  const names = [...catalogSwift.matchAll(/(?:SceneInfo\(id:\s*"[^"]+",\s*|Place\()name:\s*"([^"]+)"/g)].map(m => m[1]);
  const unused = es.map(([k]) => k).filter(k => !used.has(normal(k)) && !names.includes(k));
  assert.deepEqual(unused, []);
});

test("no Spanish is written in the Swift code itself", () => {
  const found = [];
  for (const [file, text] of Object.entries(swift)) {
    text.split("\n").forEach((line, i) => {
      if (/^\s*\/\/\//.test(line) || /^\s*\/\//.test(line) || /NSLog|StatusLog/.test(line)) return;
      // A city's own name (listed, or the test's faked location) is the same in both languages.
      if (/Place\(name:\s*"(Bogotá|Córdoba)"/.test(line)) return;
      const code = line.replace(/\/\/.*$/, "");
      for (const m of code.matchAll(/"((?:[^"\\]|\\.)*)"/g)) {
        if (/[áéíóúñ¿¡ÁÉÍÓÚ]|\b(el|la|los|las|de|del|que|para|con|una|tu|tus|desde|según)\b/.test(m[1])) found.push(`${file}:${i + 1}: ${m[1].slice(0, 60)}`);
      }
    });
  }
  assert.deepEqual(found, []);
});

test("the location prompt is in English, with its Spanish version", () => {
  const plist = parseStrings(read("mac/Screensun/es.lproj/InfoPlist.strings"));
  const keys = plist.map(([k]) => k).sort();
  assert.deepEqual(keys, ["NSLocationUsageDescription", "NSLocationWhenInUseUsageDescription"]);
  for (const [, v] of plist) assert.match(v, /ubicación/);
  const project = read("mac/project.yml");
  for (const key of keys) assert.match(project, new RegExp(`${key}: Screensun uses your approximate location`));
  assert.match(project, /developmentLanguage: en/);
  assert.equal((project.match(/CFBundleLocalizations: \[en, es\]/g) || []).length, 2, "app and screen saver");
});

test("the What's new notes have both languages and cover the newest version in the changelog (#49)", () => {
  const { versions } = JSON.parse(read("mac/Screensun/whats-new.json"));
  assert.ok(Array.isArray(versions) && versions.length >= 1);
  const seen = new Set();
  for (const v of versions) {
    assert.match(v.version, /^\d+\.\d+\.\d+$/, v.version);
    assert.ok(!seen.has(v.version), `duplicate version ${v.version}`); seen.add(v.version);
    assert.ok(v.en.length >= 1 && v.en.length <= 6, `${v.version}: 1 to 6 lines`);
    assert.equal(v.es.length, v.en.length, `${v.version}: same number of lines in English and Spanish`);
    for (const line of [...v.en, ...v.es]) assert.ok(line.trim() && line.length <= 220, `${v.version}: ${line}`);
    assert.notDeepEqual(v.es, v.en, `${v.version}: the Spanish lines are translated`);
  }
  const newest = read("CHANGELOG.md").match(/^## (\d+\.\d+\.\d+)/m)[1];
  assert.ok(seen.has(newest), `whats-new.json has no notes for ${newest}, the newest version in CHANGELOG.md`);
});
