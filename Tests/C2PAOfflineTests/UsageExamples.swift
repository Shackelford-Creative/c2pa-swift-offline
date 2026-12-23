// The examples of docs/USAGE.md, as tests. When an example changes, change it in both places.
// Run on the iOS Simulator (docs/BUILDING.md, "Run the tests"); the library has no macOS slice.
// The tests run against the library CI builds, whose checksum must equal Package.swift's, so they
// test the released bytes. Every check that must pass has a case that must fail.

import C2PA
import CoreGraphics
import Crypto
import Foundation
import ImageIO
import SwiftASN1
import Testing
import UniformTypeIdentifiers
import X509

// MARK: - docs/USAGE.md, "1. Settings that never reach the network"

/// Settings for signing with no network: no allowed hosts, no trust or OCSP check, no remote
/// manifest, no time stamp, no thumbnail.
let offlineSettings = C2PASettingsDefinition(
    version: 1,
    core: CoreSettings(allowedNetworkHosts: []),
    verify: VerifySettings(
        verifyAfterSign: false, verifyTrust: false, ocspFetch: false, remoteManifestFetch: false),
    builder: BuilderSettingsDefinition(
        thumbnail: ThumbnailSettings(enabled: false),
        autoTimestampAssertion: TimeStampSettings(enabled: false)))

func makeOfflineContext() throws -> C2PAContext {
    try C2PAContext(settings: C2PASettings(definition: offlineSettings))
}

// MARK: - docs/USAGE.md, "2. A signing certificate"

/// A self-issued certificate for one P-256 key, with the extensions the C2PA library requires of
/// a signing certificate. Readers show such a signature as valid but from an unknown signer.
func selfIssuedCertificatePEM(for key: P256.Signing.PrivateKey, commonName: String) throws -> String {
    let certificateKey = Certificate.PrivateKey(key)
    let name = try DistinguishedName { CommonName(commonName) }
    let keyIdentifier = SubjectKeyIdentifier(hash: certificateKey.publicKey)
    // 1.3.6.1.4.1.62558.2.1: the C2PA claim-signing extended key usage.
    let claimSigning: ASN1ObjectIdentifier = [1, 3, 6, 1, 4, 1, 62558, 2, 1]
    let extensions = try Certificate.Extensions {
        Critical(BasicConstraints.notCertificateAuthority)
        keyIdentifier
        AuthorityKeyIdentifier(keyIdentifier: keyIdentifier.keyIdentifier)
        Critical(KeyUsage(digitalSignature: true))
        try ExtendedKeyUsage([ExtendedKeyUsage.Usage(oid: claimSigning), .emailProtection])
    }
    let now = Date()
    let certificate = try Certificate(
        version: .v3,
        serialNumber: Certificate.SerialNumber(),
        publicKey: certificateKey.publicKey,
        notValidBefore: now.addingTimeInterval(-3600),
        notValidAfter: now.addingTimeInterval(365 * 24 * 3600),
        issuer: name,
        subject: name,
        signatureAlgorithm: .ecdsaWithSHA256,
        extensions: extensions,
        issuerPrivateKey: certificateKey)
    return try certificate.serializeAsPEM().pemString
}

// MARK: - docs/USAGE.md, "3. Sign a file"

/// A manifest that says the file was captured by a camera.
func captureManifestJSON(appName: String, appVersion: String, format: String) -> String {
    """
    {
      "claim_version": 2,
      "format": "\(format)",
      "claim_generator_info": [{ "name": "\(appName)", "version": "\(appVersion)" }],
      "assertions": [{
        "label": "c2pa.actions.v2",
        "data": { "actions": [{
          "action": "c2pa.created",
          "digitalSourceType": "http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture"
        }] }
      }]
    }
    """
}

/// Signs `source` into `destination` with a new P-256 key. The private key never leaves the
/// closure: the library hands it the bytes to sign and gets a DER signature back.
@discardableResult
func signFile(at source: URL, to destination: URL, format: String) throws -> Data {
    let key = P256.Signing.PrivateKey()
    let signer = try Signer(
        algorithm: .es256,
        certificateChainPEM: try selfIssuedCertificatePEM(for: key, commonName: "Example App"),
        tsa: nil
    ) { bytes in
        try key.signature(for: bytes).derRepresentation
    }
    let builder = try Builder(
        context: try makeOfflineContext(),
        manifestJSON: captureManifestJSON(appName: "Example App", appVersion: "1.0", format: format))
    return try builder.sign(
        format: format,
        source: try Stream(readFrom: source),
        destination: try Stream(writeTo: destination),
        signer: signer)
}

// MARK: - docs/USAGE.md, "4. Read Content Credentials"

/// The manifest store of a file as JSON, or nil when the file has none.
func contentCredentialsJSON(of file: URL, format: String) throws -> String? {
    do {
        let reader = try Reader(context: try makeOfflineContext(), format: format, stream: try Stream(readFrom: file))
        return try reader.json()
    } catch let error as C2PAError {
        if case .api(let message) = error, message.contains("ManifestNotFound") { return nil }
        throw error
    }
}

// MARK: - Tests

/// A small JPEG made on the device, so the tests need no image file.
func makeJPEG(at url: URL) throws {
    let width = 64, height = 48
    let context = try #require(
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = try #require(context.makeImage())
    let destination = try #require(
        CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
}

func temporaryURL(_ name: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + name)
}

@Test func signsAJPEGAndReadsItBack() throws {
    let source = temporaryURL("in.jpg")
    let signed = temporaryURL("out.jpg")
    defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: signed) }
    try makeJPEG(at: source)

    let store = try signFile(at: source, to: signed, format: "image/jpeg")
    #expect(!store.isEmpty)

    let json = try #require(try contentCredentialsJSON(of: signed, format: "image/jpeg"))
    #expect(json.contains("Example App"))
    #expect(json.contains("c2pa.created"))
}

@Test func anUnsignedFileHasNoContentCredentials() throws {
    let source = temporaryURL("plain.jpg")
    defer { try? FileManager.default.removeItem(at: source) }
    try makeJPEG(at: source)
    #expect(try contentCredentialsJSON(of: source, format: "image/jpeg") == nil)
}

@Test func theSettingsAllowNoNetworkHost() throws {
    let data = try JSONEncoder().encode(offlineSettings)
    let text = String(decoding: data, as: UTF8.self)
    #expect(!text.contains("http"))
}

// MARK: - The signature is checked, not only that signing returned

/// The validation result of a file's active manifest, read with the library's own validator.
struct Validation {
    let state: String
    let success: Set<String>
    let failure: Set<String>
}

func validation(of file: URL, format: String) throws -> Validation {
    let json = try #require(try contentCredentialsJSON(of: file, format: format))
    let store = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    let results = try #require(store["validation_results"] as? [String: Any])
    let active = try #require(results["activeManifest"] as? [String: Any])
    func codes(_ key: String) -> Set<String> {
        Set((active[key] as? [[String: Any]] ?? []).compactMap { $0["code"] as? String })
    }
    return Validation(
        state: try #require(store["validation_state"] as? String), success: codes("success"),
        failure: codes("failure"))
}

/// Copies a file the tests made into the folder named by C2PA_SWIFT_OFFLINE_TEST_OUTPUT, when it
/// is set, so CI can read it with a second reader (c2patool; docs/BUILDING.md, "Cross-check with
/// c2patool"). xcodebuild passes it as TEST_RUNNER_C2PA_SWIFT_OFFLINE_TEST_OUTPUT.
func keepForCrossCheck(_ file: URL, as name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["C2PA_SWIFT_OFFLINE_TEST_OUTPUT"] else { return }
    let destination = URL(fileURLWithPath: folder).appendingPathComponent(name)
    try? FileManager.default.removeItem(at: destination)
    try FileManager.default.copyItem(at: file, to: destination)
}

@Test func aSignedFileValidates() throws {
    let source = temporaryURL("in.jpg")
    let signed = temporaryURL("out.jpg")
    defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: signed) }
    try makeJPEG(at: source)
    try signFile(at: source, to: signed, format: "image/jpeg")

    try keepForCrossCheck(signed, as: "signed.jpg")
    let result = try validation(of: signed, format: "image/jpeg")
    #expect(result.state == "Valid")
    #expect(result.success.contains("claimSignature.validated"))
    #expect(result.success.contains("assertion.dataHash.match"))
    #expect(result.failure.isEmpty)
}

@Test func anAlteredFileFailsValidation() throws {
    let source = temporaryURL("in.jpg")
    let signed = temporaryURL("out.jpg")
    defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: signed) }
    try makeJPEG(at: source)
    try signFile(at: source, to: signed, format: "image/jpeg")

    // Change one byte of the compressed image data, which follows the manifest and ends with the
    // two-byte end-of-image marker. The byte and the new value avoid 0xFF and the byte after a
    // 0xFF, so the file's structure stays readable and only its hash changes.
    var bytes = try Data(contentsOf: signed)
    var index = bytes.endIndex - 3
    while bytes[index] == 0xFF || bytes[index] == 0xFE || bytes[index - 1] == 0xFF { index -= 1 }
    bytes[index] += 1
    try bytes.write(to: signed)
    try keepForCrossCheck(signed, as: "altered.jpg")

    let result = try validation(of: signed, format: "image/jpeg")
    #expect(result.state == "Invalid")
    #expect(result.failure.contains("assertion.dataHash.mismatch"))
}

@Test func aSignatureFromAnotherKeyFailsValidation() throws {
    let source = temporaryURL("in.jpg")
    let signed = temporaryURL("out.jpg")
    defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: signed) }
    try makeJPEG(at: source)

    // The certificate names one key; the signature is made with another.
    let certifiedKey = P256.Signing.PrivateKey()
    let otherKey = P256.Signing.PrivateKey()
    let signer = try Signer(
        algorithm: .es256,
        certificateChainPEM: try selfIssuedCertificatePEM(for: certifiedKey, commonName: "Example App"),
        tsa: nil
    ) { bytes in
        try otherKey.signature(for: bytes).derRepresentation
    }
    let builder = try Builder(
        context: try makeOfflineContext(),
        manifestJSON: captureManifestJSON(appName: "Example App", appVersion: "1.0", format: "image/jpeg"))
    try builder.sign(
        format: "image/jpeg", source: try Stream(readFrom: source), destination: try Stream(writeTo: signed),
        signer: signer)
    try keepForCrossCheck(signed, as: "wrong-key.jpg")

    let result = try validation(of: signed, format: "image/jpeg")
    #expect(result.state == "Invalid")
    #expect(result.failure.contains("claimSignature.mismatch"))
}
