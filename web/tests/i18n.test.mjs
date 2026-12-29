// The web page's text in English and Spanish (#19).
import { test } from "node:test";
import assert from "node:assert/strict";
import { page, i18n, weatherMath } from "./load.mjs";

const { STRINGS, pickLang, translate } = i18n();
const placeholders = s => [...s.matchAll(/\{(\w+)\}/g)].map(m => m[1]).sort();

const scenesBlock = page.slice(page.indexOf("const SCENES = ["), page.indexOf("\n];", page.indexOf("const SCENES = [")));
const scenes = [...scenesBlock.matchAll(/^\s{4}id:\s*"([^"]+)",\s*name:\s*"([^"]+)"/gm)].map(m => ({ id: m[1], name: m[2] }));
const placesBlock = page.slice(page.indexOf("const PLACES = ["), page.indexOf("].map", page.indexOf("const PLACES = [")));
const places = [...placesBlock.matchAll(/\["([a-z]+)",\s*"([^"]+)"/g)].map(m => ({ id: m[1], name: m[2] }));

test("English and Spanish have the same keys, with the same placeholders", () => {
  assert.deepEqual(Object.keys(STRINGS.es).sort(), Object.keys(STRINGS.en).sort());
  for (const key of Object.keys(STRINGS.en)) {
    assert.deepEqual(placeholders(STRINGS.es[key]), placeholders(STRINGS.en[key]), key);
    assert.ok(STRINGS.es[key].trim(), `empty Spanish text for ${key}`);
  }
});

test("every scene and listed city has a name in both languages, and English matches the list", () => {
  assert.ok(scenes.length >= 5 && places.length >= 10);
  for (const s of scenes) assert.equal(STRINGS.en["scene." + s.id], s.name, s.id);
  for (const p of places) assert.equal(STRINGS.en["city." + p.id], p.name, p.id);
  for (const key of Object.keys(STRINGS.en).filter(k => /^(scene|city)\./.test(k))) {
    const id = key.split(".")[1];
    assert.ok(scenes.some(s => s.id === id) || places.some(p => p.id === id), `${key} names nothing on the page`);
  }
});

test("every weather label has its text", () => {
  const W = weatherMath();
  const at = (cover, precip = 0, code = 0) => W.parseWeather({ current: { cloud_cover: cover, precipitation: precip, weather_code: code, time: 0 } }, 0);
  const labels = new Set([5, 40, 75, 95].map(c => W.weatherShade(at(c)).label));
  for (const code of [51, 73, 45]) labels.add(W.weatherShade(at(30, 0, code)).label);
  assert.equal(labels.size, 7);
  for (const l of labels) for (const lang of ["en", "es"]) assert.ok(STRINGS[lang]["sky." + l], `${lang} sky.${l}`);
});

test("every data-t key on the page exists", () => {
  const keys = [...page.matchAll(/data-t(?:-title|-aria)?="([^"]+)"/g)].map(m => m[1]);
  assert.ok(keys.length >= 10, `${keys.length} keys`);
  for (const k of keys) assert.ok(k in STRINGS.en, k);
});

test("every t() key in the script exists", () => {
  const keys = [...page.matchAll(/\bt\("([a-zA-Z]+)"/g)].map(m => m[1]);
  assert.ok(keys.length >= 10, `${keys.length} keys`);
  for (const k of keys) assert.ok(k in STRINGS.en, k);
});

test("the language: the app's choice first, then the browser's, else English", () => {
  assert.equal(pickLang("es", ["en-US"]), "es");
  assert.equal(pickLang(null, ["es-AR", "en"]), "es");
  assert.equal(pickLang(null, ["fr-FR", "es"]), "es");
  assert.equal(pickLang("EN", ["es"]), "en");
  assert.equal(pickLang(null, ["fr", "de"], "it"), "en");
  assert.equal(pickLang(undefined, [], undefined), "en");
});

test("translate fills values and falls back to English", () => {
  assert.equal(translate("es", "timeIn", { city: "Cordoba" }), "Hora de Cordoba");
  assert.equal(translate("en", "weatherNow", { label: "clear", cover: 10 }), "Real weather: clear, 10 % clouds. ");
  assert.equal(translate("fr", "now"), "Now");
  assert.equal(translate("es", "no.such.key"), "no.such.key");
});

test("no Spanish text is left outside the tables", () => {
  const a = page.indexOf("// ---- i18n:start"), b = page.indexOf("// ---- i18n:end");
  const rest = page.slice(0, a) + page.slice(b);
  const found = [];
  rest.split("\n").forEach((line, i) => {
    const code = line.replace(/\/\/.*$/, "");
    for (const m of code.matchAll(/"([^"]*)"|`([^`]*)`|>([^<>{}]*[A-Za-z][^<>{}]*)</g)) {
      const text = m[1] ?? m[2] ?? m[3] ?? "";
      if (text === "Bogotá") continue;   // the same in both languages
      if (/[áéíóúñ¿¡]|\b(el|la|los|las|de|del|que|para|con|una|tu|sin|hora|luz)\b/i.test(text)) found.push(`${i + 1}: ${text.slice(0, 60)}`);
    }
  });
  assert.deepEqual(found, []);
});
