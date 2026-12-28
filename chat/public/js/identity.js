// Identity: seed -> key -> signatures.
//
// The seed is turned into a key and dropped; it is never stored or sent. The
// private key is a NON-EXTRACTABLE WebCrypto key -- the reason for using
// WebCrypto over a JS Ed25519 library: it can sign, but its bytes cannot be
// read back out. Origin isolation keeps other sites away from it; the CSP in
// app.rb keeps injected script from using it.

import * as canonical from "./canonical.js";
import * as seed from "./seed.js";
import * as vault from "./vault.js";

const DB_NAME = "reputablechat";
const STORE = "identity";
const KEY_ID = "current";

// DER prefix for a PKCS8-wrapped Ed25519 private key, followed by 32 raw bytes.
const PKCS8_PREFIX = new Uint8Array([
  0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06,
  0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20,
]);

export function b64url(bytes) {
  let binary = "";
  for (const b of new Uint8Array(bytes)) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function fromB64url(text) {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/");
  const binary = atob(padded + "=".repeat((4 - (padded.length % 4)) % 4));
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

// Memory-hard by necessity. A usernameless login has nothing to salt with, so
// an attacker grinds candidate seeds against every registered key at once --
// the cost of breaking SOME account is 2**80 / users, not 2**80. Argon2id is
// what makes each guess expensive enough for that to stay out of reach.
// Parameters come from the server's config so they can be raised later without
// invalidating anyone's identity, as long as `domain` stays put.
async function stretch(phrase, kdf) {
  if (!globalThis.hashwasm?.argon2id) throw new Error("argon2 did not load");

  return globalThis.hashwasm.argon2id({
    password: seed.normalize(phrase),
    salt: new TextEncoder().encode(kdf.domain),
    parallelism: kdf.parallelism,
    iterations: kdf.iterations,
    memorySize: kdf.memory_kib,
    hashLength: 32,
    outputType: "binary",
  });
}

// Imports once as extractable purely to read the public half out of the JWK,
// then re-imports the private key non-extractable and lets the first one go.
async function importKeypair(rawSeed) {
  const pkcs8 = new Uint8Array(PKCS8_PREFIX.length + 32);
  pkcs8.set(PKCS8_PREFIX, 0);
  pkcs8.set(rawSeed, PKCS8_PREFIX.length);

  const extractable = await crypto.subtle.importKey("pkcs8", pkcs8, "Ed25519", true, ["sign"]);
  const jwk = await crypto.subtle.exportKey("jwk", extractable);

  const privateKey = await crypto.subtle.importKey(
    "jwk",
    { kty: "OKP", crv: "Ed25519", x: jwk.x, d: jwk.d },
    "Ed25519",
    false, // non-extractable: this is the point
    ["sign"],
  );

  return { privateKey, pubkey: jwk.x };
}

export async function deriveFromSeed(phrase, kdf) {
  const reason = await seed.validate(phrase, kdf.min_words);
  if (reason) throw new Error(reason);

  const rawSeed = await stretch(phrase, kdf);
  const identity = await importKeypair(rawSeed);
  // The vault key comes off the same expensive derivation, separated by domain
  // rather than by a second Argon2id pass -- which would double the wait at
  // login for nothing HKDF does not already give. Derived before the seed is
  // wiped, because after that there is nothing left to derive from.
  const vaultKey = await vault.deriveKey(rawSeed, kdf.vault_domain);
  rawSeed.fill(0);

  return { ...identity, vaultKey };
}

// --- persistence -------------------------------------------------------
//
// A CryptoKey survives structured cloning, so the non-extractable key can live
// in IndexedDB across a page refresh without its bytes ever being exposed.
// Memory-only storage would die on every refresh, which is not a log out --
// this matches "stays until you log off" more literally.

function openDb() {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, 1);
    request.onupgradeneeded = () => request.result.createObjectStore(STORE);
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

function transact(db, mode, fn) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction(STORE, mode);
    const request = fn(tx.objectStore(STORE));
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

export async function remember(identity) {
  const db = await openDb();
  await transact(db, "readwrite", (s) => s.put(identity, KEY_ID));
  db.close();
}

export async function recall() {
  const db = await openDb();
  const stored = await transact(db, "readonly", (s) => s.get(KEY_ID));
  db.close();
  return stored || null;
}

export async function forget() {
  const db = await openDb();
  await transact(db, "readwrite", (s) => s.delete(KEY_ID));
  db.close();
}

// --- signing -----------------------------------------------------------

export async function sign(identity, payload) {
  const signature = await crypto.subtle.sign("Ed25519", identity.privateKey, canonical.bytes(payload));
  return b64url(signature);
}

// The two signed shapes that are not records, and that the rules do not
// govern: the login challenge and the vault.
export const PURPOSE = {
  LOGIN: "reputablechat:login:v1",
  VAULT: "reputablechat:vault:v1",
};

// These must match lib/reputable_chat/cryptography/payload.rb exactly.
export function loginPayload({ pubkey, nonce, origin, ts }) {
  return { purpose: PURPOSE.LOGIN, pubkey, nonce, origin, ts };
}

// `revision` sits outside the ciphertext so the server can reject a rollback
// on a document it can otherwise make nothing of.
export function vaultPayload({ pubkey, revision, ciphertext, iv, ts }) {
  return { purpose: PURPOSE.VAULT, pubkey, revision, ciphertext, iv, ts };
}

// --- chain records -------------------------------------------------------
//
// docs/project/rules/v0.001.md says what each field means. A field with no
// value is left out rather than written as null, so a record has one
// spelling, and the lists the rules require sorted are sorted here: the chain
// refuses an unsorted one rather than sorting it, since sorting would change
// what was signed.

export const RULES_VERSION = "v0.001";
export const CHAT = "chat";

export const recordType = (kind, app = null) =>
  ["reputablechat", kind, RULES_VERSION, app].filter(Boolean).join(":");

const SORTED = ["ack", "target", "endorse"];

export function recordPayload(kind, fields, app = null) {
  const payload = { type: recordType(kind, app) };
  for (const [name, value] of Object.entries(fields)) {
    if (value === null || value === undefined) continue;
    payload[name] = SORTED.includes(name) ? [...new Set(value)].sort() : value;
  }
  return payload;
}

// `id` is the account ID, absent on the first declaration, whose record hash
// becomes it. The handle is the title, the bio the body, and the avatar the
// first file. An account need not have a handle, and an empty one is left out:
// a title is never blank.
export function identityPayload({ id = null, pubkey, handle = null, bio = "", avatar = null, ack, ts }) {
  return recordPayload("identity", {
    id, pubkey, title: handle || null, body: bio, file: avatar ? [avatar] : null, ack, ts,
  });
}

// `scores` maps an account ID to { reputation, trust }, both decimal STRINGS:
// canonical serialization refuses floats, and the Blocked line is
// `reputation > 0`, which binary floating point cannot be trusted to land on.
// `derived` is the same shape, for accounts further away.
export function attestationPayload({ id, pubkey, scores, derived = null, ack, ts }) {
  return recordPayload("attestation", { id, pubkey, scores, derived, body: "", ack, ts });
}

// A reply names the message it answers in target.
export function messagePayload({ id, pubkey, body, ack, ts, target = null }) {
  return recordPayload("message", { id, pubkey, body, ack, ts, target }, CHAT);
}

export function reactionPayload({ id, pubkey, body, target, ack, ts }) {
  return recordPayload("reaction", { id, pubkey, body, target, ack, ts }, CHAT);
}

export function noticePayload({ id, pubkey, kind, body, ack, ts, title = null }) {
  return recordPayload("notice", { id, pubkey, kind, title, body, ack, ts });
}

// What the server takes: the payload as the exact canonical string signed,
// and the signature over it.
export async function signRecord(identity, payload) {
  return { payload: canonical.dump(payload), signature: await sign(identity, payload) };
}

// Verifies a blob the server handed back against a public key.
export async function verifyBlob(pubkey, blob) {
  try {
    const key = await crypto.subtle.importKey(
      "jwk", { kty: "OKP", crv: "Ed25519", x: pubkey }, "Ed25519", false, ["verify"],
    );
    return await crypto.subtle.verify(
      "Ed25519", key, fromB64url(blob.signature), new TextEncoder().encode(blob.payload),
    );
  } catch {
    return false;
  }
}
