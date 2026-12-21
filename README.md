# Memoriatus

An offline macOS app that trains you to remember your own passwords,
using the testing effect: recalling a password from memory, on a spaced
schedule, is what makes it stick.

Add an app (GitHub, your bank, anything), add profiles under it with a
name, an optional email/username, and the password. Then test yourself:
random profile, a chosen profile, or whatever is due today. Get it right
and it comes back later (1, 3, 7, 14, 30, 60, 120 days). Get it wrong and
it comes back today.

Two modes:

- **Classic** — flat colors, big simple cards, profiles in a dropdown.
- **Memory Palace** — a first-person Kowloon Walled City cyberpunk alley
  (SceneKit). Every app is a neon shopfront sign, always in the same
  place; every profile is a door under it. Walk with WASD, drag to look,
  click a door to recall its password there. The location is the mnemonic.

## Security model

Memoriatus never stores your passwords.

- Each password is run through PBKDF2-HMAC-SHA256 (600,000 iterations,
  16-byte random salt) and only the hash is kept. The app can check your
  answer, but it cannot reveal the password — not after a wrong answer,
  not ever. There is nothing to decrypt.
- The vault file (app names, profile names, emails, hashes) is AES-GCM
  encrypted with a random key in the macOS Keychain, readable only while
  the Mac is unlocked. It lives in
  `~/Library/Application Support/Memoriatus/vault.bin`.
- Fully offline. No accounts, no network calls, no analytics.

Honest limits: a weak password can still be guessed offline against its
hash if someone copies your vault file — the slow hash makes each guess
expensive, but use real passwords. Anyone using your unlocked Mac can open
the app and guess at profiles, same as any unlocked password manager.
If you forget a password for good, reset it at the service and re-add the
profile; Memoriatus cannot recover it for you, by design.

## Install (no building)

Every push builds the app on GitHub Actions and publishes
`Memoriatus.dmg` to the [latest release](https://github.com/timetocodeig/memoriatus/releases/latest).
Download the DMG, open it, and
drag `Memoriatus` into the Applications folder shown next to it.

First launch: macOS will say it could not verify the app is free of
malware. That is Gatekeeper, not a detection: the app is ad-hoc signed
and not notarized (see SIGNING.md). Click **Done**, then open
**System Settings → Privacy & Security**, scroll down, and click
**Open Anyway**, then **Open**. macOS saves that as an exception, so
every later launch is a normal double-click. You only do this once per
install. No commands needed.

## Build from source

Requires Xcode Command Line Tools (`xcode-select --install`).

```bash
bash build.command
```

That compiles the Swift sources and installs `Memoriatus.app` into
`~/Applications`, then opens it. You can also double-click
`build.command` in Finder.

## Layout

- `Sources/Models.swift` — app/profile model, spacing ladder
- `Sources/Crypto.swift` — PBKDF2 verifier, Keychain-held AES-GCM vault key
- `Sources/Store.swift` — encrypted vault load/save, test bookkeeping
- `Sources/ContentView.swift` — Classic mode, add/test sheets
- `Sources/PalaceView.swift` — SceneKit memory-palace alley
- `Sources/MemoriatusApp.swift` — app entry point
