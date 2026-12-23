// A minimal program that links the C2PA module the way an app does (statically, with dead-code
// stripping) and calls its signing and reading paths, so the linked binary contains everything
// those paths can reach. CI builds it for iOS and runs scripts/check-no-networking.sh on it
// (docs/NETWORK-FREE.md). It is never shipped or run.
import C2PA
import Crypto
import Foundation

let settings = C2PASettingsDefinition(
    version: 1,
    core: CoreSettings(allowedNetworkHosts: []),
    verify: VerifySettings(verifyAfterSign: false, verifyTrust: false, ocspFetch: false, remoteManifestFetch: false),
    builder: BuilderSettingsDefinition(
        thumbnail: ThumbnailSettings(enabled: false),
        autoTimestampAssertion: TimeStampSettings(enabled: false)))

let arguments = CommandLine.arguments
guard arguments.count == 4 else { exit(2) }
let source = URL(fileURLWithPath: arguments[1])
let destination = URL(fileURLWithPath: arguments[2])
let certificatePEM = (try? String(contentsOfFile: arguments[3], encoding: .utf8)) ?? ""
let key = P256.Signing.PrivateKey()

for format in ["image/jpeg", "image/heic", "image/x-adobe-dng"] {
    _ = try? {
        let signer = try Signer(algorithm: .es256, certificateChainPEM: certificatePEM, tsa: nil) { bytes in
            try key.signature(for: bytes).derRepresentation
        }
        let builder = try Builder(
            context: C2PAContext(settings: C2PASettings(definition: settings)), manifestJSON: "{}")
        try builder.sign(
            format: format, source: Stream(readFrom: source), destination: Stream(writeTo: destination),
            signer: signer)
        let reader = try Reader(
            context: C2PAContext(settings: C2PASettings(definition: settings)), format: format,
            stream: Stream(readFrom: destination))
        _ = try reader.json()
    }()
}
