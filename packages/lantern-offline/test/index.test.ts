import { test } from "node:test";
import assert from "node:assert/strict";
import {
  generateKeypair, keypairFromSeed, keypairFromSolanaSecret, toSolanaSecret, sign, verify,
  toQR, fromQR, message, NonceBook, acceptPayment,
} from "../src/index.js";

const seed = new Uint8Array(32).fill(7);

test("addresses are valid Solana base58 public keys", () => {
  const kp = keypairFromSeed(seed);
  assert.equal(kp.publicKey.length, 32);
  assert.match(kp.address, /^[1-9A-HJ-NP-Za-km-z]{32,44}$/);
});

test("Solana secret key export round-trips", () => {
  const kp = generateKeypair();
  const back = keypairFromSolanaSecret(toSolanaSecret(kp));
  assert.equal(back.address, kp.address);
});

test("signs and verifies offline", () => {
  const kp = keypairFromSeed(seed);
  const p = sign(kp, { to: "Cara's Coffee", amount: 450 });
  assert.deepEqual(verify(p), { ok: true });
});

test("message format matches the iPhone app", () => {
  const p = { v: 1, from: "Abc", to: "Shop", amt: 450, cur: "EUR", n: "xyz", ts: 1700000000 };
  assert.equal(message(p), "lantern|v1|Abc|Shop|450|EUR|xyz|1700000000");
});

test("tampered amount fails", () => {
  const p = sign(keypairFromSeed(seed), { to: "Shop", amount: 450 });
  assert.equal(verify({ ...p, amt: 4500 }).ok, false);
});

test("tampered payee fails", () => {
  const p = sign(keypairFromSeed(seed), { to: "Shop", amount: 450 });
  assert.equal(verify({ ...p, to: "Thief" }).ok, false);
});

test("signature from another key fails", () => {
  const p = sign(keypairFromSeed(seed), { to: "Shop", amount: 450 });
  const other = generateKeypair();
  assert.equal(verify({ ...p, from: other.address }).ok, false);
});

test("missing or garbage signature fails cleanly", () => {
  const p = sign(keypairFromSeed(seed), { to: "Shop", amount: 450 });
  assert.equal(verify({ ...p, sig: undefined }).ok, false);
  assert.equal(verify({ ...p, sig: "0OIl" }).ok, false);
  assert.equal(verify({ ...p, from: "not-base58!" }).ok, false);
});

test("expired intents are rejected when a max age is set", () => {
  const p = sign(keypairFromSeed(seed), { to: "Shop", amount: 450, timestamp: 1000 });
  assert.deepEqual(verify(p, { maxAgeSeconds: 60, now: 2000 }), { ok: false, reason: "expired" });
});

test("QR round-trip keeps the signature valid", () => {
  const p = sign(keypairFromSeed(seed), { to: "Shop", amount: 199 });
  const back = fromQR(toQR(p));
  assert.ok(back);
  assert.deepEqual(verify(back!), { ok: true });
});

test("non-Lantern QR codes are ignored", () => {
  assert.equal(fromQR("https://example.com"), null);
  assert.equal(fromQR("LANTERN1:%%%"), null);
});

test("seller checks: amount, double-spend", () => {
  const kp = keypairFromSeed(seed);
  const book = new NonceBook();
  const qr = toQR(sign(kp, { to: "Shop", amount: 500 }));
  assert.deepEqual(acceptPayment(qr, 400, new NonceBook()), { ok: false, reason: "amount-mismatch" });
  assert.equal(acceptPayment(qr, 500, book).ok, true);
  assert.deepEqual(acceptPayment(qr, 500, book), { ok: false, reason: "already-used" });
  const saved = new NonceBook(book.toJSON());
  assert.deepEqual(acceptPayment(qr, 500, saved), { ok: false, reason: "already-used" });
});

test("rejects bad amounts and payee names", () => {
  const kp = keypairFromSeed(seed);
  assert.throws(() => sign(kp, { to: "Shop", amount: 0 }));
  assert.throws(() => sign(kp, { to: "Shop", amount: 4.5 }));
  assert.throws(() => sign(kp, { to: "A|B", amount: 100 }));
});
