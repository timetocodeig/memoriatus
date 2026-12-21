# Signing and notarization

Right now Memoriatus is ad-hoc signed (`codesign --sign -`) and not
notarized, so Gatekeeper blocks the first launch of a downloaded copy
with "could not verify ... free of malware". Users allow it once via
System Settings → Privacy & Security → Open Anyway; macOS then saves an
exception and later launches are normal.

Making that warning never appear requires Apple's process, and there is
no free version of it:

1. Join the Apple Developer Program ($99/year; enrollment requires
   being the legal age of majority in your region).
2. Create a **Developer ID Application** certificate.
3. Sign with the hardened runtime:
   `MEMORIATUS_SIGN_IDENTITY="Developer ID Application: NAME (TEAMID)" bash build.command`
   (build.command already switches to hardened-runtime signing when
   this variable is set).
4. Notarize the DMG with `notarytool` using an App Store Connect API
   key, then staple the ticket with `xcrun stapler staple Memoriatus.dmg`.

In CI, that means storing the certificate (.p12, base64), its password,
and the notary API key as GitHub Actions secrets, importing the
certificate into a temporary keychain in the workflow, and adding
notarize + staple steps after the DMG is made. None of those secrets
exist yet, so the workflow currently ships the ad-hoc build.

A self-signed certificate does not help: Gatekeeper only trusts
Developer ID signatures plus a notarization ticket.
