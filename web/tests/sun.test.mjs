// Sun position and sunrise/sunset (#15). The page uses SunCalc's algorithm; these tests compare it
// with NOAA's sunrise equation, an independent method, and with facts that don't need a table
// (polar night, midnight sun, noon altitude, daylight saving days).
import test from "node:test";
import assert from "node:assert/strict";
import { sunMath } from "./load.mjs";

const { sunPosition, offsetMin, msFromLocal, sunDay } = sunMath();
const rad = Math.PI / 180;

/** NOAA's sunrise/sunset in local minutes (https://gml.noaa.gov/grad/solcalc/solareqns.PDF). */
function noaa(y, m, d, lat, lon, tz) {
  const doy = (Date.UTC(y, m - 1, d) - Date.UTC(y, 0, 0)) / 864e5;
  const g = 2 * Math.PI / 365 * (doy - 1);
  const eqtime = 229.18 * (0.000075 + 0.001868 * Math.cos(g) - 0.032077 * Math.sin(g)
    - 0.014615 * Math.cos(2 * g) - 0.040849 * Math.sin(2 * g));
  const decl = 0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g) - 0.006758 * Math.cos(2 * g)
    + 0.000907 * Math.sin(2 * g) - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g);
  const cosH = Math.cos(90.833 * rad) / (Math.cos(lat * rad) * Math.cos(decl)) - Math.tan(lat * rad) * Math.tan(decl);
  if (cosH > 1 || cosH < -1) return null;   // no sunrise or no sunset that day
  const ha = Math.acos(cosH) / rad;
  const noonUtc = Date.UTC(y, m - 1, d, 12);
  const off = offsetMin(noonUtc, tz);
  const wrap = x => ((x % 1440) + 1440) % 1440;
  return { rise: wrap(720 - 4 * (lon + ha) - eqtime + off), set: wrap(720 - 4 * (lon - ha) - eqtime + off) };
}

const hhmm = mins => `${String(Math.floor(mins / 60)).padStart(2, "0")}:${String(Math.round(mins % 60)).padStart(2, "0")}`;

// Seven cities, both hemispheres, near the equator, and around both solstices.
const cities = [
  ["Buenos Aires", -34.60, -58.38, "America/Argentina/Buenos_Aires"],
  ["Madrid", 40.42, -3.70, "Europe/Madrid"],
  ["London", 51.51, -0.13, "Europe/London"],
  ["New York", 40.71, -74.01, "America/New_York"],
  ["Tokyo", 35.68, 139.69, "Asia/Tokyo"],
  ["Sydney", -33.87, 151.21, "Australia/Sydney"],
  ["Quito", -0.18, -78.47, "America/Guayaquil"],
];
const dates = [[2026, 3, 20], [2026, 6, 21], [2026, 9, 23], [2026, 12, 21]];

for (const [name, lat, lon, tz] of cities) {
  for (const [y, m, d] of dates) {
    test(`${name} ${y}-${m}-${d}: sunrise and sunset match NOAA within 4 minutes`, () => {
      const ours = sunDay(y, m, d, lat, lon, tz), ref = noaa(y, m, d, lat, lon, tz);
      assert.ok(ref, "NOAA has a sunrise and a sunset");
      assert.notEqual(ours.rise, null, "has a sunrise");
      assert.notEqual(ours.set, null, "has a sunset");
      assert.ok(Math.abs(ours.rise - ref.rise) <= 4, `sunrise ${hhmm(ours.rise)} vs NOAA ${hhmm(ref.rise)}`);
      assert.ok(Math.abs(ours.set - ref.set) <= 4, `sunset ${hhmm(ours.set)} vs NOAA ${hhmm(ref.set)}`);
    });
  }
}

test("Buenos Aires on the December solstice: the long day of the southern summer", () => {
  const { rise, set } = sunDay(2026, 12, 21, -34.60, -58.38, "America/Argentina/Buenos_Aires");
  assert.ok(rise > 5 * 60 + 20 && rise < 6 * 60, `sunrise ${hhmm(rise)} around 05:40`);
  assert.ok(set > 19 * 60 + 50 && set < 20 * 60 + 25, `sunset ${hhmm(set)} around 20:05`);
});

test("Quito: about 12 hours of daylight all year", () => {
  for (const [y, m, d] of dates) {
    const { rise, set } = sunDay(y, m, d, -0.18, -78.47, "America/Guayaquil");
    const hours = (set - rise) / 60;
    assert.ok(hours > 11.9 && hours < 12.3, `${y}-${m}-${d}: ${hours.toFixed(2)} h`);
  }
});

test("Tromsø in December: polar night, no sunrise or sunset", () => {
  const { alts, rise, set } = sunDay(2026, 12, 21, 69.65, 18.96, "Europe/Oslo");
  assert.equal(rise, null);
  assert.equal(set, null);
  assert.ok(Math.max(...alts) < -0.833, `highest altitude ${Math.max(...alts).toFixed(1)}°`);
});

test("Tromsø in June: midnight sun, the sun never sets", () => {
  const { alts, rise, set } = sunDay(2026, 6, 21, 69.65, 18.96, "Europe/Oslo");
  assert.equal(rise, null);
  assert.equal(set, null);
  assert.ok(Math.min(...alts) > -0.833, `lowest altitude ${Math.min(...alts).toFixed(1)}°`);
});

test("noon altitude follows 90° minus latitude plus declination", () => {
  // At the equinox the declination is ~0, so the highest altitude is ~90° - |latitude|.
  for (const [name, lat, lon, tz] of cities) {
    const { alts } = sunDay(2026, 3, 20, lat, lon, tz);
    const top = Math.max(...alts);
    assert.ok(Math.abs(top - (90 - Math.abs(lat))) < 2.5, `${name}: ${top.toFixed(1)}° vs ${(90 - Math.abs(lat)).toFixed(1)}°`);
  }
});

test("the sun is due north at local noon in Buenos Aires and due south in Madrid", () => {
  const north = (b) => Math.min(b, 360 - b);
  const ba = sunDay(2026, 6, 21, -34.60, -58.38, "America/Argentina/Buenos_Aires");
  const baNoon = ba.alts.indexOf(Math.max(...ba.alts)) * 10;
  const baPos = sunPosition(msFromLocal(2026, 6, 21, baNoon, "America/Argentina/Buenos_Aires"), -34.60, -58.38);
  assert.ok(north(baPos.bearing) < 10, `Buenos Aires bearing ${baPos.bearing.toFixed(0)}°`);
  const mad = sunDay(2026, 6, 21, 40.42, -3.70, "Europe/Madrid");
  const madNoon = mad.alts.indexOf(Math.max(...mad.alts)) * 10;
  const madPos = sunPosition(msFromLocal(2026, 6, 21, madNoon, "Europe/Madrid"), 40.42, -3.70);
  assert.ok(Math.abs(madPos.bearing - 180) < 10, `Madrid bearing ${madPos.bearing.toFixed(0)}°`);
});

test("daylight saving days: local times shift by an hour, not by a day", () => {
  // London moves its clocks forward on 2026-03-29, New York on 2026-03-08, Sydney back on 2026-04-05.
  for (const [lat, lon, tz, [y, m, d], sign] of [
    [51.51, -0.13, "Europe/London", [2026, 3, 29], 1],
    [40.71, -74.01, "America/New_York", [2026, 3, 8], 1],
    [-33.87, 151.21, "Australia/Sydney", [2026, 4, 5], -1],
  ]) {
    const before = sunDay(y, m, d - 1, lat, lon, tz), after = sunDay(y, m, d, lat, lon, tz);
    const shift = after.rise - before.rise;
    assert.ok(Math.abs(shift - 60 * sign) < 6, `${tz}: sunrise moved ${shift.toFixed(0)} min`);
  }
});

test("msFromLocal and offsetMin agree on a few known offsets", () => {
  assert.equal(offsetMin(Date.UTC(2026, 0, 15, 12), "America/Argentina/Buenos_Aires"), -180);
  assert.equal(offsetMin(Date.UTC(2026, 6, 15, 12), "Europe/Madrid"), 120);
  assert.equal(offsetMin(Date.UTC(2026, 0, 15, 12), "Australia/Sydney"), 660);
  assert.equal(msFromLocal(2026, 1, 15, 12 * 60, "America/Argentina/Buenos_Aires"), Date.UTC(2026, 0, 15, 15));
});
