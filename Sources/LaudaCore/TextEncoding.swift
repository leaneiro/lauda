import Foundation

/// The encodings Lauda reads a file in with certainty, and writes it back
/// in as it came, behind the same byte order mark (features/F03,
/// ENCODING-01.1 and ENCODING-01.2). Lauda never writes over a file it
/// didn't read with certainty: whatever else a file is, its text is only
/// shown, as best it can be read (ENCODING-01.3).
public enum TextEncoding: CaseIterable, Sendable {
    /// Also an empty file's, and a new document's.
    case utf8
    case utf8WithByteOrderMark
    /// UTF-16 is read with certainty only behind its mark, which says the
    /// order of its bytes.
    case utf16LittleEndian
    case utf16BigEndian

    /// The bytes a file in this encoding starts with.
    var byteOrderMark: [UInt8] {
        switch self {
        case .utf8: []
        case .utf8WithByteOrderMark: [0xEF, 0xBB, 0xBF]
        case .utf16LittleEndian: [0xFF, 0xFE]
        case .utf16BigEndian: [0xFE, 0xFF]
        }
    }

    /// `text` as a file in this encoding holds it.
    public func encode(_ text: String) -> Data {
        var data = Data(byteOrderMark)
        switch self {
        case .utf8, .utf8WithByteOrderMark:
            data.append(contentsOf: text.utf8)
        case .utf16LittleEndian, .utf16BigEndian:
            data.reserveCapacity(data.count + text.utf16.count * 2)
            for unit in text.utf16 {
                withUnsafeBytes(of: self == .utf16BigEndian ? unit.bigEndian : unit.littleEndian) { data.append(contentsOf: $0) }
            }
        }
        return data
    }

    /// A file's text, and whether Lauda read it with certainty.
    ///
    /// A file is read with certainty when the text goes back to the very
    /// bytes it came from, in an encoding its mark names, or in UTF-8 with
    /// no zero byte when it has no mark. Anything else is shown as best it
    /// can be: in the encoding its mark names, UTF-32's too, with U+FFFD
    /// where the bytes break it (ENCODING-01.9); as Windows-1252 when it has
    /// zero bytes and no mark, or no character in it is UTF-8
    /// (ENCODING-01.8); in UTF-8 otherwise, U+FFFD and all.
    public static func decode(_ data: Data) -> DecodedText {
        let bytes = [UInt8](data)
        // UTF-32's little endian mark starts with UTF-16's, so it is
        // looked for first.
        if let utf32 = utf32Marks.first(where: { bytes.starts(with: $0.mark) }) {
            return .unsure(decodeUTF32(bytes.dropFirst(utf32.mark.count), bigEndian: utf32.bigEndian))
        }
        let marked = allCases.first { !$0.byteOrderMark.isEmpty && bytes.starts(with: $0.byteOrderMark) }
        let encoding = marked ?? .utf8
        let text = encoding.decodeAsBestItCan(bytes.dropFirst(encoding.byteOrderMark.count))
        if encoding.encode(text) == data, marked != nil || !bytes.contains(0) {
            return DecodedText(text: text, encoding: encoding)
        }
        if marked == nil, bytes.contains(0) || !hasMultibyteUTF8(bytes) {
            return .unsure(decodeWindows1252(bytes))
        }
        return .unsure(text)
    }

    /// The text of `bytes`, which follow the mark, with U+FFFD for each run
    /// of bytes that isn't this encoding and for a unit cut short at the end.
    private func decodeAsBestItCan(_ bytes: ArraySlice<UInt8>) -> String {
        switch self {
        case .utf8, .utf8WithByteOrderMark:
            return String(decoding: bytes, as: UTF8.self)
        case .utf16LittleEndian, .utf16BigEndian:
            let units: [UInt16] = Self.codeUnits(of: bytes, bigEndian: self == .utf16BigEndian)
            return String(decoding: units, as: UTF16.self) + (bytes.count.isMultiple(of: 2) ? "" : "\u{FFFD}")
        }
    }

    private static let utf32Marks: [(mark: [UInt8], bigEndian: Bool)] = [
        ([0xFF, 0xFE, 0x00, 0x00], false),
        ([0x00, 0x00, 0xFE, 0xFF], true),
    ]

    private static func decodeUTF32(_ bytes: ArraySlice<UInt8>, bigEndian: Bool) -> String {
        let units: [UInt32] = codeUnits(of: bytes, bigEndian: bigEndian)
        return String(decoding: units, as: UTF32.self) + (bytes.count.isMultiple(of: 4) ? "" : "\u{FFFD}")
    }

    /// `bytes` as code units of `Unit`'s width, in the order given. A unit
    /// cut short at the end is left out.
    private static func codeUnits<Unit: FixedWidthInteger & UnsignedInteger>(of bytes: ArraySlice<UInt8>, bigEndian: Bool) -> [Unit] {
        let width = Unit.bitWidth / 8
        return bytes.withUnsafeBytes { raw in
            stride(from: 0, through: raw.count - width, by: width).map { offset in
                let unit = raw.loadUnaligned(fromByteOffset: offset, as: Unit.self)
                return bigEndian ? Unit(bigEndian: unit) : Unit(littleEndian: unit)
            }
        }
    }

    /// Whether some character in `bytes` is UTF-8 of more than one byte.
    /// A file in Windows-1252 or Latin-1 holds one only by chance: a letter
    /// or symbol from 0xC2 to 0xF4 right before one to three bytes from 0x80
    /// to 0xBF (curly quotes, dashes, symbols), such as "é”…".
    private static func hasMultibyteUTF8(_ bytes: [UInt8]) -> Bool {
        var iterator = bytes.makeIterator()
        var decoder = UTF8()
        while true {
            switch decoder.decode(&iterator) {
            case .scalarValue(let scalar) where !scalar.isASCII: return true
            case .scalarValue, .error: continue
            case .emptyInput: return false
            }
        }
    }

    /// Windows-1252 is Latin-1 with punctuation, a few letters and the euro
    /// sign where Latin-1 has control characters, from 0x80 to 0x9F. Its
    /// five bytes with no character stay those control characters, as
    /// browsers read them.
    private static func decodeWindows1252(_ bytes: [UInt8]) -> String {
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: bytes.map { byte in
            windows1252Range.contains(byte) ? windows1252Characters[Int(byte - windows1252Range.lowerBound)] : Unicode.Scalar(byte)
        })
        return String(scalars)
    }

    private static let windows1252Range: ClosedRange<UInt8> = 0x80...0x9F
    private static let windows1252Characters: [Unicode.Scalar] = [
        "\u{20AC}", "\u{81}", "\u{201A}", "\u{192}", "\u{201E}", "\u{2026}", "\u{2020}", "\u{2021}",
        "\u{2C6}", "\u{2030}", "\u{160}", "\u{2039}", "\u{152}", "\u{8D}", "\u{17D}", "\u{8F}",
        "\u{90}", "\u{2018}", "\u{2019}", "\u{201C}", "\u{201D}", "\u{2022}", "\u{2013}", "\u{2014}",
        "\u{2DC}", "\u{2122}", "\u{161}", "\u{203A}", "\u{153}", "\u{9D}", "\u{17E}", "\u{178}",
    ]
}

/// A file's text, and how it goes back to the file.
public struct DecodedText: Equatable, Sendable {
    public let text: String
    /// The encoding the file was read in with certainty, which the text is
    /// written back in. Nil when Lauda isn't sure of it: the file is never
    /// written over (ENCODING-01.3).
    public let encoding: TextEncoding?

    /// A text Lauda isn't sure of. A zero byte is no text, and shows as
    /// U+FFFD, as the preview shows it anyway (CommonMark replaces it). A
    /// copy of the text then has no zero byte either, and reads back with
    /// certainty (ENCODING-01.10).
    fileprivate static func unsure(_ text: String) -> DecodedText {
        DecodedText(text: text.replacingOccurrences(of: "\u{0}", with: "\u{FFFD}"), encoding: nil)
    }
}
