// The update signing and appcast for Sparkle (#9). Runs on Linux, with Node's own Ed25519.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createPublicKey, verify } from "node:crypto";
import { execFileSync } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { appcast, newSeed, privateKeyFromSeed, publicKeyFor, signData } from "../../mac/release/sparkle.mjs";

const tool = fileURLToPath(new URL("../../mac/release/sparkle.mjs", import.meta.url));
const SPKI_PREFIX = Buffer.from("302a300506032b6570032100", "hex");
const publicKeyObject = b64 => createPublicKey({ key: Buffer.concat([SPKI_PREFIX, Buffer.from(b64, "base64")]), format: "der", type: "spki" });

// RFC 8032, section 7.1, test 1: a known seed, its public key and the signature of the empty message.
const rfcSeed = Buffer.from("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60", "hex").toString("base64");
const rfcPublic = Buffer.from("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a", "hex").toString("base64");
const rfcSignature = "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b";

test("a seed gives the public key and signatures of RFC 8032, as Sparkle's ed25519 does", () => {
  const key = privateKeyFromSeed(rfcSeed);
  assert.equal(publicKeyFor(key), rfcPublic);
  assert.equal(Buffer.from(signData(key, Buffer.alloc(0)), "base64").toString("hex"), rfcSignature);
});

test("the signature of an archive checks out with the public key", () => {
  const key = privateKeyFromSeed(newSeed());
  const data = Buffer.from("PK\u0003\u0004 pretend zip");
  const signature = signData(key, data);
  assert.ok(verify(null, data, publicKeyObject(publicKeyFor(key)), Buffer.from(signature, "base64")));
  assert.ok(!verify(null, Buffer.from("other"), publicKeyObject(publicKeyFor(key)), Buffer.from(signature, "base64")));
});

test("keys in the wrong format are refused with a clear message", () => {
  assert.throws(() => privateKeyFromSeed(""), /32 bytes/);
  assert.throws(() => privateKeyFromSeed(Buffer.alloc(96).toString("base64")), /older 96-byte/);
  assert.throws(() => privateKeyFromSeed(Buffer.alloc(31).toString("base64")), /31 bytes/);
});

test("the appcast has what Sparkle needs, escaped", () => {
  const out = appcast({
    version: "1.2.0", build: 85, url: "https://github.com/gadots/Screensun/releases/download/v1.2.0/Screensun.zip",
    length: 1234, signature: "c2ln+/==", notes: "## New\n- A & B <b> ]]> done", date: "2026-12-29T00:00:00Z",
  });
  assert.match(out, /<sparkle:version>85<\/sparkle:version>/);
  assert.match(out, /<sparkle:shortVersionString>1\.2\.0<\/sparkle:shortVersionString>/);
  assert.match(out, /<sparkle:minimumSystemVersion>13\.0<\/sparkle:minimumSystemVersion>/);
  assert.match(out, /<enclosure url="https:\/\/github\.com\/gadots\/Screensun\/releases\/download\/v1\.2\.0\/Screensun\.zip" length="1234" type="application\/octet-stream" sparkle:edSignature="c2ln\+\/=="\/>/);
  assert.match(out, /<pubDate>Tue, 29 Dec 2026 00:00:00 GMT<\/pubDate>/);
  assert.match(out, /<description sparkle:format="markdown"><!\[CDATA\[## New\n- A & B <b> ]]]]><!\[CDATA\[> done\]\]><\/description>/);
});

test("the appcast refuses a missing signature or a build that isn't a number", () => {
  const base = { version: "1.2.0", build: 85, url: "https://x/y.zip", length: 1, signature: "s" };
  assert.throws(() => appcast({ ...base, signature: "" }), /signature is missing/);
  assert.throws(() => appcast({ ...base, build: "1.2" }), /whole number/);
  assert.doesNotMatch(appcast({ ...base, notes: "  " }), /<description/);
});

test("the command line signs a file and writes an appcast whose signature verifies", () => {
  const dir = mkdtempSync(join(tmpdir(), "sparkle-"));
  const zip = join(dir, "Screensun.zip");
  writeFileSync(zip, Buffer.from("zip bytes"));
  const env = { ...process.env, SPARKLE_PRIVATE_KEY: execFileSync("node", [tool, "keygen"]).toString().trim() };
  const pub = execFileSync("node", [tool, "public-key"], { env }).toString().trim();
  const out = execFileSync("node", [tool, "appcast", "--archive", zip, "--url", "http://127.0.0.1:8765/Screensun.zip",
    "--version", "9.0.1", "--build", "901"], { env }).toString();
  const signature = out.match(/sparkle:edSignature="([^"]+)"/)[1];
  assert.match(out, /length="9"/);
  assert.ok(verify(null, Buffer.from("zip bytes"), publicKeyObject(pub), Buffer.from(signature, "base64")));
  assert.equal(execFileSync("node", [tool, "sign", zip], { env }).toString().trim(), signature);
  // Without the key it stops, and never prints a key.
  assert.throws(() => execFileSync("node", [tool, "public-key"], { env: { PATH: process.env.PATH }, stdio: "pipe" }), /SPARKLE_PRIVATE_KEY is not set/);
});
