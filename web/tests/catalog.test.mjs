// The Mac app and the web page each keep a list of scenes and of cities (#15). If they drift apart,
// the menu offers a scene the page doesn't know, or a city lands somewhere else.
import test from "node:test";
import assert from "node:assert/strict";
import { page, catalogSwift } from "./load.mjs";

const swiftScenes = [...catalogSwift.matchAll(/SceneInfo\(id:\s*"([^"]+)",\s*name:\s*"([^"]+)"\)/g)].map(m => [m[1], m[2]]);
const scenesBlock = page.slice(page.indexOf("const SCENES = ["), page.indexOf("\n];", page.indexOf("const SCENES = [")));
const webScenes = [...scenesBlock.matchAll(/^\s{4}id:\s*"([^"]+)",\s*name:\s*"([^"]+)"/gm)].map(m => [m[1], m[2]]);

const swiftPlaces = [...catalogSwift.matchAll(/Place\(name:\s*"([^"]+)",\s*latitude:\s*(-?[\d.]+),\s*longitude:\s*(-?[\d.]+),\s*timeZone:\s*"([^"]+)"\)/g)]
  .map(m => [m[1], +m[2], +m[3], m[4]]);
const placesBlock = page.slice(page.indexOf("const PLACES = ["), page.indexOf("].map", page.indexOf("const PLACES = [")));
const webPlaces = [...placesBlock.matchAll(/\["[a-z]+",\s*"([^"]+)",\s*(-?[\d.]+),\s*(-?[\d.]+),\s*"([^"]+)"\]/g)]
  .map(m => [m[1], +m[2], +m[3], m[4]]);

test("both lists of scenes were found", () => {
  assert.ok(swiftScenes.length >= 5, `Catalog.swift: ${swiftScenes.length}`);
  assert.ok(webScenes.length >= 5, `index.html: ${webScenes.length}`);
});

test("the app and the page have the same scenes, with the same names, in the same order", () => {
  assert.deepEqual(swiftScenes, webScenes);
});

test("the app's default scene exists on the page", () => {
  const def = catalogSwift.match(/defaultSceneID\s*=\s*"([^"]+)"/)[1];
  assert.ok(webScenes.some(([id]) => id === def), `default scene "${def}"`);
});

test("the app and the page have the same cities, coordinates and time zones", () => {
  assert.ok(swiftPlaces.length >= 10, `Catalog.swift: ${swiftPlaces.length}`);
  assert.deepEqual(swiftPlaces, webPlaces);
});
