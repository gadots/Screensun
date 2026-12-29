#!/usr/bin/env node
// Signs Screensun updates and writes the appcast that Sparkle reads (#9). Plain Node, no packages, so it
// runs the same on GitHub's Linux and Mac runners and in the unit tests.
//
// The private key is Sparkle's own format: the base64 of a 32-byte Ed25519 seed, as `generate_keys -x`
// exports it. It comes from the SPARKLE_PRIVATE_KEY environment variable and is never printed.
//
//   node mac/release/sparkle.mjs public-key            the SUPublicEDKey for the key in SPARKLE_PRIVATE_KEY
//   node mac/release/sparkle.mjs sign FILE             the sparkle:edSignature of FILE
//   node mac/release/sparkle.mjs appcast --archive Screensun.zip --url URL --version 1.2.0 --build 85 \
//        [--notes notes.md] [--min-os 13.0] [--date 2026-12-29T00:00:00Z]
//   node mac/release/sparkle.mjs keygen                a new throwaway key, for the automated tests only
import { createPrivateKey, createPublicKey, sign, randomBytes } from "node:crypto";
import { readFileSync, statSync } from "node:fs";
import { fileURLToPath } from "node:url";

// PKCS#8 wrapper for a raw Ed25519 seed (RFC 8410).
const PKCS8_PREFIX = Buffer.from("302e020100300506032b657004220420", "hex");

export function privateKeyFromSeed(base64) {
  const seed = Buffer.from(String(base64 ?? "").trim(), "base64");
  if (seed.length === 96) {
    throw new Error("This is Sparkle's older 96-byte key format. Make a new key with generate_keys (Sparkle 2.4 or later).");
  }
  if (seed.length !== 32) throw new Error(`The private key must be the base64 of 32 bytes; it is ${seed.length} bytes.`);
  return createPrivateKey({ key: Buffer.concat([PKCS8_PREFIX, seed]), format: "der", type: "pkcs8" });
}

/** The base64 public key, as Info.plist's SUPublicEDKey wants it. */
export function publicKeyFor(privateKey) {
  const spki = createPublicKey(privateKey).export({ format: "der", type: "spki" });
  return spki.subarray(spki.length - 32).toString("base64");
}

/** The base64 Ed25519 signature of the archive's bytes, as Sparkle checks it. */
export function signData(privateKey, data) {
  return sign(null, data, privateKey).toString("base64");
}

export function newSeed() {
  return randomBytes(32).toString("base64");
}

const xml = s => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const cdata = s => `<![CDATA[${String(s).replaceAll("]]>", "]]]]><![CDATA[>")}]]>`;

/**
 * One-item appcast. Sparkle offers the update when `build` (CFBundleVersion) is higher than the installed
 * one, and rejects it unless the archive's signature matches the SUPublicEDKey of the installed app.
 */
export function appcast({ version, build, url, length, signature, notes = "", minOS = "13.0", date = new Date() }) {
  for (const [name, value] of Object.entries({ version, build, url, length, signature })) {
    if (value === undefined || value === null || value === "") throw new Error(`appcast: ${name} is missing`);
  }
  if (!/^\d+$/.test(String(build))) throw new Error(`appcast: build must be a whole number, not ${build}`);
  if (!/^https?:\/\//.test(url)) throw new Error(`appcast: url must be http(s), not ${url}`);
  const description = notes.trim()
    ? `\n      <description sparkle:format="markdown">${cdata(notes.trim())}</description>`
    : "";
  return `<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Screensun</title>
    <item>
      <title>Screensun ${xml(version)}</title>
      <pubDate>${new Date(date).toUTCString()}</pubDate>
      <sparkle:version>${xml(build)}</sparkle:version>
      <sparkle:shortVersionString>${xml(version)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>${xml(minOS)}</sparkle:minimumSystemVersion>${description}
      <enclosure url="${xml(url)}" length="${xml(length)}" type="application/octet-stream" sparkle:edSignature="${xml(signature)}"/>
    </item>
  </channel>
</rss>
`;
}

function args(list) {
  const out = {};
  for (let i = 0; i < list.length; i++) {
    if (!list[i].startsWith("--")) throw new Error(`unexpected argument ${list[i]}`);
    out[list[i].slice(2)] = list[++i];
  }
  return out;
}

function key() {
  if (!process.env.SPARKLE_PRIVATE_KEY?.trim()) throw new Error("SPARKLE_PRIVATE_KEY is not set");
  return privateKeyFromSeed(process.env.SPARKLE_PRIVATE_KEY);
}

function main([command, ...rest]) {
  switch (command) {
    case "public-key":
      return publicKeyFor(key());
    case "sign":
      return signData(key(), readFileSync(rest[0]));
    case "keygen":
      return newSeed();
    case "appcast": {
      const a = args(rest);
      if (!a.archive) throw new Error("appcast: --archive is missing");
      const data = readFileSync(a.archive);
      return appcast({
        version: a.version, build: a.build, url: a.url, minOS: a["min-os"] ?? "13.0",
        length: statSync(a.archive).size, signature: signData(key(), data),
        notes: a.notes ? readFileSync(a.notes, "utf8") : "", date: a.date ?? new Date(),
      }).trimEnd();
    }
    default:
      throw new Error("usage: sparkle.mjs public-key | sign FILE | appcast --archive … | keygen");
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  try {
    console.log(main(process.argv.slice(2)));
  } catch (error) {
    console.error(`sparkle.mjs: ${error.message}`);
    process.exit(1);
  }
}
