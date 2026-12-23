# Frequently asked questions

**Is this an official C2PA or Content Authenticity Initiative project?**
No. It is an independent build of the open-source c2pa-rs library and c2pa-swift wrapper, which
are maintained by the Content Authenticity Initiative's contributors. Don't report problems with
c2pa-swift-offline to them.

**Can I contribute?**
Not code: the project doesn't accept outside code contributions (CONTRIBUTING.md). Bug reports
and feature requests are welcome as GitHub issues, and security problems go privately as
SECURITY.md says. You can use and fork the package under its licence.

**Does it make any network requests?**
No. The HTTP client and socket code aren't compiled in, and CI checks the built binaries for
networking symbols (NETWORK-FREE.md). Your app's own code can of course still use the network.

**Are signatures made with it valid Content Credentials?**
Yes: the format and the cryptography are c2pa-rs's own. Whether a reader trusts the signer
depends on the certificate (USAGE.md, section 2). A self-issued certificate gives a valid
signature from an unknown signer.

**Can I get a trusted time stamp?**
Not from this library: a time-stamp authority is a network service. The manifest still records
the time your app states.

**Which iOS versions?**
iOS and iPadOS 26.0 and later. For another minimum, build your own copy (BUILDING.md, "Another
minimum iOS").

**macOS, watchOS, visionOS, Android?**
Not built. The scripts target iOS only; c2pa-rs itself supports more platforms.

**What does it add to my app's size?**
Not measured for this release. The device slice of the static library is large before linking;
the linker keeps only what your app calls. Measure your app's Release build.

**Who uses it?**
It was made for Photivra Nope Camera, an open-source iPhone camera app that links no networking
code, and is written for any app.

**How do I verify the release I downloaded?**
SwiftPM checks the SHA-256 checksum pinned in `Package.swift`. To check that the release was
built from this source, build it yourself (BUILDING.md) and compare the checksum.

**Where do I report a security problem?**
See [SECURITY.md](../SECURITY.md).
