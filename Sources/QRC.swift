import Foundation
import CommonCrypto
import Compression

/// QQ Music QRC decryption: hex -> 3DES-ECB (fixed key) -> zlib inflate -> UTF-8.
enum QRC {
    // 24-byte fixed key used by QQ Music QRC
    private static let key: [UInt8] = Array("!@#)(*$%123ZXC!@!@#)(NHL".utf8)

    static func hexToBytes(_ hex: String) -> Data? {
        let chars = Array(hex.utf8)
        guard chars.count % 2 == 0 else { return nil }
        var out = Data(capacity: chars.count / 2)
        func val(_ c: UInt8) -> UInt8? {
            switch c {
            case 48...57: return c - 48
            case 65...70: return c - 55
            case 97...102: return c - 87
            default: return nil
            }
        }
        var i = 0
        while i < chars.count {
            guard let hi = val(chars[i]), let lo = val(chars[i + 1]) else { return nil }
            out.append((hi << 4) | lo)
            i += 2
        }
        return out
    }

    /// Decrypt a hex-encoded QRC payload into the plaintext text (XML or raw QRC).
    static func decryptHex(_ hex: String) -> String? {
        guard let data = hexToBytes(hex), !data.isEmpty, data.count % 8 == 0 else { return nil }
        var out = Data(count: data.count)
        var outLen = 0
        let status: CCCryptorStatus = data.withUnsafeBytes { inPtr -> CCCryptorStatus in
            out.withUnsafeMutableBytes { outPtr -> CCCryptorStatus in
                CommonCrypto.CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithm3DES), CCOptions(0), key, key.count, nil, inPtr.baseAddress, data.count, outPtr.baseAddress, data.count, &outLen)
            }
        }
        guard status == kCCSuccess, outLen > 0 else { return nil }
        let plain = Data(out.prefix(outLen))
        let inflated = inflateZlib(plain) ?? plain
        return String(data: inflated, encoding: .utf8)
    }

    /// zlib stream (RFC1950) -> raw deflate -> data
    static func inflateZlib(_ data: Data) -> Data? {
        guard data.count > 6 else { return nil }
        let raw = data.subdata(in: 2..<(data.count - 4))
        guard !raw.isEmpty else { return nil }
        let streamPtr = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { streamPtr.deallocate() }
        guard compression_stream_init(streamPtr, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else { return nil }
        defer { compression_stream_destroy(streamPtr) }
        let bufSize = 64 * 1024
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: bufSize)
        defer { dst.deallocate() }
        var out = Data()
        let ok: Bool = raw.withUnsafeBytes { (srcPtr: UnsafeRawBufferPointer) -> Bool in
            guard let base = srcPtr.bindMemory(to: UInt8.self).baseAddress else { return false }
            streamPtr.pointee.src_ptr = base
            streamPtr.pointee.src_size = raw.count
            while true {
                streamPtr.pointee.dst_ptr = dst
                streamPtr.pointee.dst_size = bufSize
                let status = compression_stream_process(streamPtr, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                let produced = bufSize - streamPtr.pointee.dst_size
                if produced > 0 { out.append(dst, count: produced) }
                if status == COMPRESSION_STATUS_END { return true }
                if status != COMPRESSION_STATUS_OK { return false }
            }
        }
        return ok ? out : nil
    }

    /// Extract LyricContent from the decrypted QRC XML, or return as-is if plain text.
    static func extractQrcText(from decrypted: String) -> String? {
        if let r = decrypted.range(of: "LyricContent=\"") {
            let rest = decrypted[r.upperBound...]
            if let end = rest.firstIndex(of: "\"") {
                return unescapeXML(String(rest[..<end]))
            }
        }
        if let r = decrypted.range(of: "LyricContent='") {
            let rest = decrypted[r.upperBound...]
            if let end = rest.firstIndex(of: "'") {
                return unescapeXML(String(rest[..<end]))
            }
        }
        if decrypted.contains("[") { return decrypted }
        return nil
    }

    static func unescapeXML(_ s: String) -> String {
        var r = s
        r = r.replacingOccurrences(of: "&quot;", with: "\"")
        r = r.replacingOccurrences(of: "&apos;", with: "'")
        r = r.replacingOccurrences(of: "&lt;", with: "<")
        r = r.replacingOccurrences(of: "&gt;", with: ">")
        r = r.replacingOccurrences(of: "&#39;", with: "'")
        r = r.replacingOccurrences(of: "&amp;", with: "&")
        return r
    }
}