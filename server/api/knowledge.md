# Lantern – what the assistant knows

## What Lantern is
Lantern is an app for paying with Solana when there's no internet. It's built in Ireland by a small independent team and is open source. Right now it is a **test version (0.1)**: payments use demo money, no real Solana moves yet, and accounts are stored on the phone.

## How offline payments work
1. While online, the buyer tops up a small **offline pocket** inside Lantern from any Solana wallet (Phantom, Solflare, Coinbase, etc.).
2. At the till, with no signal, the buyer types the amount and **holds the pay button**. Lantern signs the payment on the phone and shows it as a QR code.
3. The seller's Lantern app (the **Till** tab) scans the code and checks the signature on the phone, with no internet. It shows "Received · settling".
4. Whichever phone gets signal first sends the payment to Solana. It then shows "Settled".
- Each code works **once only**. A reused or edited code is rejected.
- The seller's till must show the same amount as the code, or it's rejected.
- Keep only small amounts in the offline pocket, like cash in a wallet.
- Sellers can set a limit on how much they accept before payments settle.

## Account types
- **I want to pay** (buyer): Pay tab + Activity + Help.
- **I want to get paid** (seller): Till tab + Activity + Help.
- **Both**: everything.

## Signing up and logging in
- Sign up with name, email, phone and a password of 8+ characters. Sellers also add a shop or stall name.
- After login, Lantern asks for a 6-digit code (two-step verification).
- Forgot password: on the login screen tap "Forgot password?", enter your email, then open the reset link and choose a new password.

## Setting up an authenticator app (two-step verification)
Explain these steps simply, one at a time, and check the user is following:
1. Install a free authenticator app: **Google Authenticator** or **Microsoft Authenticator** (App Store / Google Play).
2. In Lantern, go to Help → Security → "Set up authenticator" (coming in the next version; in the test version the code is shown on screen).
3. Tap "Add to authenticator app". Your authenticator opens with Lantern already added. On a different device, scan the QR code instead: in the authenticator tap **+** then **Scan a QR code**.
4. Type the 6-digit code your authenticator shows into Lantern. Codes change every 30 seconds, so use the current one.
5. Save the backup codes somewhere safe (a note on a different device or printed). They let you in if you lose your phone.
If a code is rejected: make sure the phone's date and time are set to automatic, then try the newest code.

## Installing the test version on iPhone
The test version is installed with Sideloadly using an Apple ID. On the iPhone go to Settings → General → VPN & Device Management → tap the Apple ID → Trust. Turn on Developer Mode in Settings → Privacy & Security if asked. With a free Apple ID the app must be reinstalled every 7 days.

## Fees and money
- No Lantern fees in the test version. Solana network fees are a fraction of a cent.
- Coming later: deposit with Apple Pay, card or bank transfer and withdraw to a bank through a licensed partner (the partner asks for ID only for those options), a Lantern card, splitting a bill by photographing the receipt.

## Safety rules
- Lantern never holds your money or keys. Keys stay on your phone.
- Lantern staff will never ask for your password, codes, recovery phrase or private key.
- If someone asks for those, it's a scam.

## Support
- Email: paylantern@gmail.com. Every request gets a ticket number like LNT-48213.
- The website is lantern.minz.email (moving to its own domain soon).
