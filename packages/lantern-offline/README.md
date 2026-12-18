# @lantern/offline

Sign Solana payments with **no internet**, check them on another phone with **no internet**, and pass them between phones as a **QR code**. This is the open-source core of [Lantern](https://moeraja-dev.github.io/lantern/).

Keys are normal Solana Ed25519 keys, so a Lantern address is a normal Solana address. Built on the audited [`@noble/curves`](https://github.com/paulmillr/noble-curves) library.

## Install

```bash
npm install @lantern/offline
```

## Buyer: sign a payment offline

```ts
import { generateKeypair, sign, toQR } from "@lantern/offline";

const wallet = generateKeypair();
const payment = sign(wallet, { to: "Cara's Coffee", amount: 450, currency: "EUR" }); // amount in cents
const qrText = toQR(payment); // show this as a QR code
```

## Seller: check it offline

```ts
import { acceptPayment, NonceBook } from "@lantern/offline";

const book = new NonceBook(savedNonces);           // remembers codes already used
const result = acceptPayment(scannedText, 450, book);

if (result.ok) {
  // show "Received · settling", then save book.toJSON()
} else {
  // result.reason: "not-a-lantern-code" | "bad-signature" | "amount-mismatch" | "already-used" | ...
}
```

## What it checks
- The signature matches the buyer's address (nobody can change the amount or payee).
- The amount matches what the seller's till expects.
- Each code is used once only.
- Optional: codes older than a time limit are rejected.

## Format

The signed text is:

```
lantern|v1|<from>|<to>|<amount>|<currency>|<nonce>|<unix time>
```

QR codes are `LANTERN1:` followed by base64 JSON. Any app that builds the same text can sign and verify Lantern payments.

## Roadmap
- Durable-nonce Solana transactions, so the same signed code settles on-chain when either phone gets signal
- Multi-frame (animated) QR for larger transactions
- Local Wi-Fi relay between phones

## Licence
MIT
