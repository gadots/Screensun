// The lock screen still's size (#18): the display's own pixels, within the GPU's limit.
import { test } from "node:test";
import assert from "node:assert/strict";
import { page } from "./load.mjs";

const m = page.match(/\/\/ ---- capture-size:start[^\n]*\n([\s\S]*?)\/\/ ---- capture-size:end/);
const { captureSize } = new Function(`${m[1]}\nreturn { captureSize };`)();

test("a Retina display gets twice its points, not the live scene's 1.5x", () => {
  assert.deepEqual(captureSize(1512, 982, 2, 8192), { w: 3024, h: 1964 }); // 14-inch MacBook Pro
  assert.deepEqual(captureSize(2560, 1440, 2, 8192), { w: 5120, h: 2880 }); // Studio Display
});

test("a non-Retina display gets its own pixels", () => {
  assert.deepEqual(captureSize(1920, 1080, 1, 8192), { w: 1920, h: 1080 });
});

test("a missing or odd scale counts as 1", () => {
  for (const scale of [undefined, null, 0, -2, 0.5, NaN, "x"]) {
    assert.deepEqual(captureSize(1920, 1080, scale, 8192), { w: 1920, h: 1080 }, String(scale));
  }
});

test("it never goes past the GPU's limit, and keeps the shape", () => {
  const s = captureSize(3008, 1692, 2, 4096); // Pro Display XDR with a 4096 limit
  assert.equal(s.w, 4096);
  assert.ok(Math.abs(s.w / s.h - 3008 / 1692) < 0.01);
});
