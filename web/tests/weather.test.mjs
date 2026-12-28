// The real-weather prototype (#21): what is asked, how the answer is read, and how it greys the light.
import { test } from "node:test";
import assert from "node:assert/strict";
import { weatherMath } from "./load.mjs";

const W = weatherMath();
const NOW = Date.UTC(2026, 11, 28, 15, 0);
const at = (cover, precip = 0, code = 0, ago = 0) => ({ cover, precip, code, at: NOW - ago });

test("asks Open-Meteo for current clouds, precipitation and weather code, no API key", () => {
  const url = new URL(W.weatherUrl(-34.6037, -58.3816));
  assert.equal(url.origin + url.pathname, "https://api.open-meteo.com/v1/forecast");
  assert.equal(url.searchParams.get("current"), "cloud_cover,precipitation,weather_code");
  assert.equal(url.searchParams.has("apikey"), false);
});

test("sends the place rounded to one decimal, about 10 km", () => {
  const url = new URL(W.weatherUrl(-34.6037, -58.3816));
  assert.equal(url.searchParams.get("latitude"), "-34.6");
  assert.equal(url.searchParams.get("longitude"), "-58.4");
  const north = new URL(W.weatherUrl(51.5072, -0.1276));
  assert.equal(north.searchParams.get("latitude"), "51.5");
  assert.equal(north.searchParams.get("longitude"), "-0.1");
});

test("asks again every 30 minutes and forgets the sky after 3 hours", () => {
  assert.equal(W.WEATHER_EVERY_MS, 30 * 60e3);
  assert.equal(W.WEATHER_STALE_MS, 3 * 3600e3);
});

test("reads a normal answer", () => {
  const w = W.parseWeather({ current: { time: "2026-12-28T15:00", interval: 900, cloud_cover: 85, precipitation: 0, weather_code: 3 } }, NOW);
  assert.deepEqual(w, { cover: 85, precip: 0, code: 3, at: NOW });
});

test("rejects answers it can't trust", () => {
  for (const bad of [null, {}, { current: {} }, { current: { cloud_cover: "x" } }, { current: { cloud_cover: 140 } },
    { current: { cloud_cover: -5 } }, { current: { cloud_cover: 50, precipitation: -1 } }, { error: true, reason: "x" }]) {
    assert.equal(W.parseWeather(bad, NOW), null, JSON.stringify(bad));
  }
});

test("a missing weather code or precipitation still reads", () => {
  assert.deepEqual(W.parseWeather({ current: { cloud_cover: 10 } }, NOW), { cover: 10, precip: 0, code: -1, at: NOW });
});

test("a clear sky leaves the light as it is, a grey one is fully overcast", () => {
  assert.equal(W.weatherShade(at(0)).overcast, 0);
  assert.equal(W.weatherShade(at(20)).overcast, 0);
  assert.equal(W.weatherShade(at(95)).overcast, 1);
  assert.equal(W.weatherShade(at(100)).overcast, 1);
});

test("more clouds never give a brighter sky", () => {
  let last = -1;
  for (let c = 0; c <= 100; c += 5) {
    const o = W.weatherShade(at(c)).overcast;
    assert.ok(o >= last, `${c} %`);
    assert.ok(o >= 0 && o <= 1);
    last = o;
  }
  const half = W.weatherShade(at(57.5)).overcast;
  assert.ok(half > 0.3 && half < 0.7, String(half));
});

test("rain, drizzle, showers, storms, snow and fog are fully overcast, whatever the cloud cover says", () => {
  for (const [code, label] of [[51, "Lluvia"], [63, "Lluvia"], [81, "Lluvia"], [95, "Lluvia"], [73, "Nieve"], [45, "Niebla"], [48, "Niebla"]]) {
    const s = W.weatherShade(at(30, 0, code));
    assert.equal(s.overcast, 1, String(code));
    assert.equal(s.label, label, String(code));
  }
  assert.equal(W.weatherShade(at(30, 0.4, 2)).label, "Lluvia");
});

test("labels follow the cloud cover", () => {
  assert.equal(W.weatherShade(at(5)).label, "Despejado");
  assert.equal(W.weatherShade(at(40)).label, "Algo nublado");
  assert.equal(W.weatherShade(at(75)).label, "Nublado");
  assert.equal(W.weatherShade(at(95)).label, "Cubierto");
});

test("the weather shows only in the live light, and only while it's fresh", () => {
  assert.equal(W.weatherTarget(at(100), NOW, true), 1);
  assert.equal(W.weatherTarget(at(100), NOW, false), 0, "moving the time shows a clear sky");
  assert.equal(W.weatherTarget(at(100, 0, 3, 2 * 3600e3), NOW, true), 1, "2 hours old is still fine");
  assert.equal(W.weatherTarget(at(100, 0, 3, 4 * 3600e3), NOW, true), 0, "4 hours old is dropped");
  assert.equal(W.weatherTarget(null, NOW, true), 0, "no data: clear sky");
});
