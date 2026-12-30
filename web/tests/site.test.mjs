// The public page (#47) and its install guide (#48). Runs on Linux with the other web tests.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const root = fileURLToPath(new URL("../..", import.meta.url));
const read = path => readFileSync(root + path, "utf8");
const pages = { landing: read("site/index.html"), install: read("site/install/index.html") };
const html = pages.landing;
const scriptOf = page => page.match(/<script>([\s\S]*)<\/script>/)[1];
const script = scriptOf(html);

// Pull the constants out of a page's script without running the page.
const stringsOf = page => vm.runInNewContext(scriptOf(page).match(/const STRINGS = [\s\S]*?\n};\n/)[0] + "; STRINGS");
const { DOWNLOADS_OPEN, DOWNLOAD_URL } = vm.runInNewContext(
  script.match(/const DOWNLOADS_OPEN[\s\S]*?\n/)[0] + script.match(/const DOWNLOAD_URL[\s\S]*?\n/)[0] + "; ({ DOWNLOADS_OPEN, DOWNLOAD_URL })");
const STRINGS = stringsOf(pages.landing);
const GUIDE = stringsOf(pages.install);

test("downloads are open and point at the newest release's page", () => {
  assert.equal(DOWNLOADS_OPEN, true);
  assert.equal(DOWNLOAD_URL, "https://github.com/gadots/Screensun/releases/latest");
});

test("English and Spanish have the same text keys", () => {
  for (const S of [STRINGS, GUIDE]) assert.deepEqual(Object.keys(S.es).sort(), Object.keys(S.en).sort());
  assert.deepEqual(Object.keys(STRINGS.es.scenes).sort(), Object.keys(STRINGS.en.scenes).sort());
  for (const k of ["steps15", "steps13"]) {
    assert.equal(GUIDE.es[k].length, GUIDE.en[k].length, k);
    GUIDE.en[k].forEach((step, i) => {
      const other = GUIDE.es[k][i];
      assert.equal(Boolean(other[2]), Boolean(step[2]), `${k} step ${i + 1} has an alert in one language only`);
      if (step[2]) assert.equal(other[2][1].length, step[2][1].length, `${k} step ${i + 1} buttons`);
    });
  }
  for (const S of [STRINGS, GUIDE])
    for (const [lang, s] of Object.entries(S))
      for (const [k, v] of Object.entries(s))
        if (typeof v === "string") assert.ok(v.trim(), `${lang}.${k} is empty`);
});

test("every text on both pages has a translation", () => {
  for (const [page, S, min] of [[pages.landing, STRINGS, 20], [pages.install, GUIDE, 6]]) {
    const keys = [...page.matchAll(/data-t(?:-label)?="([^"]+)"/g)].map(m => m[1]);
    assert.ok(keys.length >= min);
    for (const k of [...keys, "pageTitle"]) for (const lang of ["en", "es"]) assert.ok(S[lang][k], `${lang}.${k} is missing`);
  }
});

test("the hero plays a day of the app's own scenes", () => {
  const show = JSON.parse(script.match(/const SHOW = (\[[^\]]*\])/)[1].replace(/'/g, '"'));
  const ids = [...read("web/index.html").matchAll(/^ *id: "([a-z]+)", name:/gm)].map(m => m[1]);
  for (const id of show) assert.ok(ids.includes(id), `${id} is not a scene`);
  for (const id of show) for (const lang of ["en", "es"]) assert.ok(STRINGS[lang].scenes[id], `${lang} name for ${id}`);
  assert.match(script, /setTime\(minute\)/);
  assert.match(script, /prefers-reduced-motion/);
  // The install steps live on their own page, linked from the landing page.
  assert.doesNotMatch(html, /id="steps"/);
  assert.match(html, /href="install\/"/);
});

test("no third-party scripts but the hub's strip and our own PostHog counter", () => {
  for (const [name, page] of Object.entries(pages)) {
    // The SideQuest Labs strip and footer, served by the hub, which is also gadots'.
    const hub = '<script src="https://gadots.github.io/shared/sidequest.js" defer></script>';
    assert.ok(page.includes(hub), "loads the SideQuest Labs strip and footer");
    // The visit counter (#75) is our own file next to the page; it loads PostHog itself.
    const counter = `<script src="${name === "install" ? "../" : ""}analytics.js" defer></script>`;
    assert.ok(page.includes(counter), `${name} loads the visit counter`);
    assert.doesNotMatch(page.replace(hub, "").replace(counter, ""), /<script[^>]+src=/);
    const outside = [...page.matchAll(/(?:src|href)="(https?:\/\/[^"]+)"/g)].map(m => new URL(m[1]).host);
    const allowed = new Set(["fonts.googleapis.com", "fonts.gstatic.com", "github.com", "gadots.github.io"]);
    for (const host of outside) assert.ok(allowed.has(host), `unexpected host ${host}`);
    assert.doesNotMatch(page, /google-analytics|googletagmanager|plausible|gtag\(/);
  }
});

test("the visit counter keeps to what we promise", () => {
  const counter = read("site/analytics.js");
  // No cookies or storage, no recordings, heatmaps, surveys or person profiles, and Do Not Track is respected.
  for (const line of [/cookieless_mode: "always"/, /person_profiles: "never"/, /disable_session_recording: true/,
    /enable_heatmaps: false/, /disable_surveys: true/, /navigator\.doNotTrack/, /globalPrivacyControl/])
    assert.match(counter, line);
  assert.doesNotMatch(counter, /\.identify\(/);
  // Only the project's public key goes in the page, never a personal API key.
  assert.match(counter, /"phc_[A-Za-z0-9]+"/);
  assert.doesNotMatch(counter, /phx_/);
  assert.match(counter, /app = "screensun"/);
  for (const name of ["download_clicked", "github_clicked", "try_in_browser_clicked"]) assert.match(counter, new RegExp(name));
  // The download event matches the page's own download link.
  assert.ok(DOWNLOAD_URL.endsWith("/gadots/Screensun/releases/latest"));
  // The scene is also the Mac app's page, so it never loads the counter.
  assert.doesNotMatch(read("web/index.html"), /analytics\.js|posthog/i);
  // The privacy answer says so in both languages.
  assert.match(STRINGS.en.a2, /PostHog, without cookies/);
  assert.match(STRINGS.es.a2, /PostHog, sin cookies/);
});

test("built for phones", () => {
  for (const page of Object.values(pages)) {
    assert.match(page, /<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">/);
    // Text is 16px or more everywhere a page sets a size in pixels. (The desktop mock-up's menu bar is
    // decoration hidden from screen readers and scales with the mock-up, in rem.)
    for (const [, px] of page.matchAll(/font(?:-size)?:\s*(\d+)px/g)) assert.ok(+px >= 16, `${px}px text`);
    // Tap targets are 48px or more.
    for (const [, px] of page.matchAll(/min-height:\s*(\d+)px/g)) assert.ok(+px >= 48, `${px}px tap target`);
  }
  assert.match(html, /<div class="desk" id="desk" aria-hidden="true">/);
  // The main button goes to the repository on GitHub until downloads open.
  assert.match(html, /id="mainCta" href="https:\/\/github\.com\/gadots\/Screensun"/);
  assert.match(script, /const REPO_URL = "https:\/\/github\.com\/gadots\/Screensun"/);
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
  const pageEn = JSON.stringify(GUIDE.en.steps15), pageEs = JSON.stringify(GUIDE.es.steps15);
  for (const s of ["Open Anyway", "Privacy & Security", "Done"]) assert.ok(pageEn.includes(s), s);
  for (const s of ["Abrir igualmente", "Privacidad y seguridad", "Listo"]) assert.ok(pageEs.includes(s), s);
});

test("the page's claims match the app", () => {
  // Every scene the app has is named on the page, in English and with the app's Spanish name.
  const names = [...read("web/index.html").matchAll(/^ *id: "[a-z]+", name: "([^"]+)"/gm)].map(m => m[1]);
  const es = Object.fromEntries([...read("mac/Shared/es.lproj/Localizable.strings").matchAll(/^"([^"]+)" = "([^"]+)";/gm)].map(m => [m[1], m[2]]));
  assert.equal(names.length, 7);
  assert.match(STRINGS.en.f2t, /^Seven /);
  assert.match(STRINGS.es.f2t, /^Siete /);
  for (const n of names) {
    assert.ok(STRINGS.en.f2.includes(n), `en f2 names ${n}`);
    assert.ok(es[n] && STRINGS.es.f2.includes(es[n]), `es f2 names ${es[n]}`);
  }
  // The frame rates in the battery answer are the ones the app uses.
  const power = read("mac/Screensun/PowerMonitor.swift");
  assert.match(power, /isOnBattery \? 15 : 30/);
  assert.match(power, /lowestFPS = 8\b/);
  assert.match(read("mac/Screensun/WallpaperController.swift"), /mostlyHiddenFPS = 4\b/);
  for (const lang of ["en", "es"]) for (const n of ["30", "15", "8", "4"]) assert.match(STRINGS[lang].a1, new RegExp(`\\b${n}\\b`), `${lang} a1 ${n}`);
  // No promises about what comes later: the page says what the app does today.
  for (const S of [STRINGS, GUIDE]) for (const s of Object.values(S))
    for (const v of Object.values(s)) if (typeof v === "string")
      assert.doesNotMatch(v, /before the launch|antes del lanzamiento|we'll|vamos a/i, v);
});

test("the install guide and the disk image agree (#55)", () => {
  // Both macOS versions start with the disk image, and keep the zip for releases that only have it.
  for (const k of ["steps15", "steps13"]) for (const lang of ["en", "es"]) {
    const first = JSON.stringify(GUIDE[lang][k][0]);
    assert.ok(first.includes("Screensun.dmg"), `${lang}.${k} starts with the disk image`);
    assert.ok(first.includes("Screensun.zip"), `${lang}.${k} still says what to do with a zip`);
  }
  // The disk image's window puts the icons where its background expects them.
  const settings = read("mac/dmg/settings.py"), drawing = read("mac/dmg/make_background.py");
  const at = name => settings.match(new RegExp(`"${name}": \\((\\d+), (\\d+)\\)`)).slice(1).map(Number);
  const [appX, appY] = drawing.match(/APP, APPS = \((\d+), (\d+)\), \((\d+), (\d+)\)/).slice(1).map(Number);
  const appsX = Number(drawing.match(/APP, APPS = \(\d+, \d+\), \((\d+),/)[1]);
  const notesY = Number(drawing.match(/^NOTES_Y = (\d+)/m)[1]);
  assert.deepEqual(at("Screensun.app"), [appX, appY]);
  assert.deepEqual(at("Applications"), [appsX, appY]);
  assert.equal(at("How to open Screensun.txt")[1], notesY);
  assert.equal(at("Cómo abrir Screensun.txt")[1], notesY);
  const [w, h] = drawing.match(/^W, H = (\d+), (\d+)/m).slice(1).map(Number);
  assert.match(settings, new RegExp(`window_rect = \\(\\(\\d+, \\d+\\), \\(${w}, ${h}\\)\\)`));
  const png = readFileSync(root + "mac/dmg/background.png");
  assert.equal(png.readUInt32BE(16), w);
  assert.equal(png.readUInt32BE(20), h);
  const png2 = readFileSync(root + "mac/dmg/background@2x.png");
  assert.equal(png2.readUInt32BE(16), 2 * w);
  // The mounted image keeps the notes the release workflow copies in.
  for (const f of ["How to open Screensun.txt", "Cómo abrir Screensun.txt"]) assert.ok(settings.includes(f), f);
});
