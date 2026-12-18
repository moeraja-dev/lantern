/**
 * Lantern offline payments: sign a payment with no internet, check it on another
 * device with no internet, and pass it between phones as a QR code.
 *
 * Keys are standard Solana Ed25519 keys, so a Lantern address is a normal Solana address.
 * This is the open-source core of Lantern (MIT).
 */
import { ed25519 } from "@noble/curves/ed25519";
import { base58, base64 } from "@scure/base";

export const QR_PREFIX = "LANTERN1:";
export const VERSION = 1;

/** A payment signed on the buyer's device. */
export interface PayIntent {
  v: number;
  /** Buyer's Solana address (base58 Ed25519 public key). */
  from: string;
  /** Who is being paid (shop name or address). */
  to: string;
  /** Amount in minor units (cents). */
  amt: number;
  /** Currency code, e.g. "EUR". */
  cur: string;
  /** One-time nonce. A seller must reject a nonce it has already accepted. */
  n: string;
  /** Unix time in seconds when it was signed. */
  ts: number;
  /** Base58 Ed25519 signature over `message(intent)`. */
  sig?: string;
}

export interface Keypair {
  /** 32-byte private seed. */
  secret: Uint8Array;
  /** 32-byte public key. */
  publicKey: Uint8Array;
  /** Solana address. */
  address: string;
}

export function generateKeypair(): Keypair {
  const secret = ed25519.utils.randomPrivateKey();
  return keypairFromSeed(secret);
}

export function keypairFromSeed(seed: Uint8Array): Keypair {
  if (seed.length !== 32) throw new Error("Seed must be 32 bytes");
  const publicKey = ed25519.getPublicKey(seed);
  return { secret: seed, publicKey, address: base58.encode(publicKey) };
}

/** Import a 64-byte base58 Solana secret key (the format Phantom and Solflare export). */
export function keypairFromSolanaSecret(secretBase58: string): Keypair {
  const bytes = base58.decode(secretBase58);
  if (bytes.length !== 64) throw new Error("Solana secret keys are 64 bytes");
  const kp = keypairFromSeed(bytes.slice(0, 32));
  if (base58.encode(bytes.slice(32)) !== kp.address) throw new Error("Secret key and public key don't match");
  return kp;
}

/** Export as a 64-byte base58 Solana secret key. */
export function toSolanaSecret(kp: Keypair): string {
  const out = new Uint8Array(64);
  out.set(kp.secret, 0);
  out.set(kp.publicKey, 32);
  return base58.encode(out);
}

/** The exact text that gets signed. Every Lantern app must build it the same way. */
export function message(p: PayIntent): string {
  return `lantern|v${p.v}|${p.from}|${p.to}|${p.amt}|${p.cur}|${p.n}|${p.ts}`;
}

export interface SignOptions {
  to: string;
  amount: number;
  currency?: string;
  nonce?: string;
  timestamp?: number;
}

/** Sign a payment. Works fully offline. */
export function sign(kp: Keypair, o: SignOptions): PayIntent {
  if (!Number.isInteger(o.amount) || o.amount <= 0) throw new Error("Amount must be a positive whole number of cents");
  if (o.to.includes("|")) throw new Error("Payee can't contain '|'");
  const intent: PayIntent = {
    v: VERSION,
    from: kp.address,
    to: o.to,
    amt: o.amount,
    cur: o.currency ?? "EUR",
    n: o.nonce ?? base58.encode(randomBytes(12)),
    ts: o.timestamp ?? Math.floor(Date.now() / 1000),
  };
  const sig = ed25519.sign(new TextEncoder().encode(message(intent)), kp.secret);
  return { ...intent, sig: base58.encode(sig) };
}

export type VerifyResult =
  | { ok: true }
  | { ok: false; reason: "no-signature" | "bad-address" | "bad-signature" | "wrong-version" | "expired" };

export interface VerifyOptions {
  /** Reject intents older than this many seconds (default: no limit). */
  maxAgeSeconds?: number;
  now?: number;
}

/** Check a payment's signature. Works fully offline. */
export function verify(p: PayIntent, o: VerifyOptions = {}): VerifyResult {
  if (p.v !== VERSION) return { ok: false, reason: "wrong-version" };
  if (!p.sig) return { ok: false, reason: "no-signature" };
  let pub: Uint8Array, sig: Uint8Array;
  try {
    pub = base58.decode(p.from);
    sig = base58.decode(p.sig);
  } catch {
    return { ok: false, reason: "bad-address" };
  }
  if (pub.length !== 32) return { ok: false, reason: "bad-address" };
  if (o.maxAgeSeconds !== undefined) {
    const now = o.now ?? Math.floor(Date.now() / 1000);
    if (now - p.ts > o.maxAgeSeconds) return { ok: false, reason: "expired" };
  }
  let good = false;
  try {
    good = ed25519.verify(sig, new TextEncoder().encode(message(p)), pub);
  } catch {
    good = false;
  }
  return good ? { ok: true } : { ok: false, reason: "bad-signature" };
}

/** Text to put in a QR code. */
export function toQR(p: PayIntent): string {
  return QR_PREFIX + base64.encode(new TextEncoder().encode(JSON.stringify(p)));
}

/** Read a QR code back into a payment. Returns null if it isn't a Lantern code. */
export function fromQR(s: string): PayIntent | null {
  if (!s.startsWith(QR_PREFIX)) return null;
  try {
    const json = new TextDecoder().decode(base64.decode(s.slice(QR_PREFIX.length)));
    const p = JSON.parse(json);
    if (typeof p.from !== "string" || typeof p.to !== "string" || !Number.isInteger(p.amt) ||
        typeof p.n !== "string" || !Number.isInteger(p.ts)) return null;
    return { v: p.v, from: p.from, to: p.to, amt: p.amt, cur: p.cur ?? "EUR", n: p.n, ts: p.ts, sig: p.sig };
  } catch {
    return null;
  }
}

/**
 * Tracks nonces a seller has accepted so the same code can't be used twice.
 * Persist `toJSON()` wherever your app stores data.
 */
export class NonceBook {
  private seen: Set<string>;
  constructor(saved: string[] = []) {
    this.seen = new Set(saved);
  }
  /** Returns false if this nonce was already used. */
  accept(p: PayIntent): boolean {
    const key = `${p.from}:${p.n}`;
    if (this.seen.has(key)) return false;
    this.seen.add(key);
    return true;
  }
  toJSON(): string[] {
    return [...this.seen];
  }
}

/** Check everything a seller should check before accepting an offline payment. */
export function acceptPayment(
  qr: string,
  expectedAmount: number,
  book: NonceBook,
  o: VerifyOptions = {},
): { ok: true; intent: PayIntent } | { ok: false; reason: string } {
  const p = fromQR(qr);
  if (!p) return { ok: false, reason: "not-a-lantern-code" };
  const v = verify(p, o);
  if (!v.ok) return { ok: false, reason: v.reason };
  if (p.amt !== expectedAmount) return { ok: false, reason: "amount-mismatch" };
  if (!book.accept(p)) return { ok: false, reason: "already-used" };
  return { ok: true, intent: p };
}

function randomBytes(n: number): Uint8Array {
  const out = new Uint8Array(n);
  globalThis.crypto.getRandomValues(out);
  return out;
}
