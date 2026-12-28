// The public page (#47) and the install steps (#48). Runs on Linux with the other web tests.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const root = fileURLToPath(new URL("../..", import.meta.url));
const read = path => readFileSync(root + path, "utf8");
const html = read("site/index.html");
const script = html.match(/<script>([\s\S]*)<\/script>/)[1];

// Pull the constants out of the page's script without running the page.
const consts = vm.runInNewContext(
  script.match(/const DOWNLOADS_OPEN[\s\S]*?\n};\n/)[0] + "; ({ DOWNLOADS_OPEN, DOWNLOAD_URL, STRINGS })");
const { DOWNLOADS_OPEN, DOWNLOAD_URL, STRINGS } = consts;

test("downloads stay closed until the owner opens them", () => {
  assert.equal(DOWNLOADS_OPEN, false);
  assert.equal(DOWNLOAD_URL, "https://github.com/gadots/Screensun/releases/latest/download/Screensun.zip");
});

test("English and Spanish have the same text keys", () => {
  assert.deepEqual(Object.keys(STRINGS.es).sort(), Object.keys(STRINGS.en).sort());
  for (const k of ["steps15", "steps13"]) {
    assert.equal(STRINGS.es[k].length, STRINGS.en[k].length, k);
    STRINGS.en[k].forEach((step, i) => {
      const other = STRINGS.es[k][i];
      assert.equal(Boolean(other[2]), Boolean(step[2]), `${k} step ${i + 1} has an alert in one language only`);
      if (step[2]) assert.equal(other[2][1].length, step[2][1].length, `${k} step ${i + 1} buttons`);
    });
  }
  for (const [lang, s] of Object.entries(STRINGS))
    for (const [k, v] of Object.entries(s))
      if (typeof v === "string") assert.ok(v.trim(), `${lang}.${k} is empty`);
});

test("every text on the page has a translation", () => {
  const keys = [...html.matchAll(/data-t(?:-label)?="([^"]+)"/g)].map(m => m[1]);
  assert.ok(keys.length > 20);
  for (const k of keys) for (const lang of ["en", "es"]) assert.ok(STRINGS[lang][k], `${lang}.${k} is missing`);
});

test("no analytics or third-party scripts, only the font", () => {
  assert.doesNotMatch(html, /<script[^>]+src=/);
  const outside = [...html.matchAll(/(?:src|href)="(https?:\/\/[^"]+)"/g)].map(m => new URL(m[1]).host);
  const allowed = new Set(["fonts.googleapis.com", "fonts.gstatic.com", "github.com", "gadots.github.io"]);
  for (const host of outside) assert.ok(allowed.has(host), `unexpected host ${host}`);
  assert.doesNotMatch(html, /google-analytics|googletagmanager|plausible|gtag\(/);
});

test("built for phones", () => {
  assert.match(html, /<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">/);
  assert.match(html, /100svh/);
  // Text is 16px or more everywhere the page sets a size in pixels.
  for (const [, px] of html.matchAll(/font(?:-size)?:\s*(\d+)px/g)) assert.ok(+px >= 16, `${px}px text`);
  // Tap targets are 48px or more.
  for (const [, px] of html.matchAll(/min-height:\s*(\d+)px/g)) assert.ok(+px >= 48, `${px}px tap target`);
  assert.match(script, /navigator\.share/);
});

test("link preview picture is 1200 by 630", () => {
  const png = readFileSync(root + "site/preview.png");
  assert.equal(png.toString("ascii", 1, 4), "PNG");
  assert.equal(png.readUInt32BE(16), 1200);
  assert.equal(png.readUInt32BE(20), 630);
  assert.match(html, /og:image" content="https:\/\/gadots\.github\.io\/Screensun\/preview\.png"/);
});

test("the install steps in the zip match the page", () => {
  const en = read("mac/install/How to open Screensun.txt");
  const es = read("mac/install/Cómo abrir Screensun.txt");
  for (const s of ["Open Anyway", "Privacy & Security", "Done", "right-click"]) assert.ok(en.includes(s), s);
  for (const s of ["Abrir igualmente", "Privacidad y seguridad", "Listo", "clic derecho"]) assert.ok(es.includes(s), s);
  const pageEn = JSON.stringify(STRINGS.en.steps15), pageEs = JSON.stringify(STRINGS.es.steps15);
  for (const s of ["Open Anyway", "Privacy & Security", "Done"]) assert.ok(pageEn.includes(s), s);
  for (const s of ["Abrir igualmente", "Privacidad y seguridad", "Listo"]) assert.ok(pageEs.includes(s), s);
});
