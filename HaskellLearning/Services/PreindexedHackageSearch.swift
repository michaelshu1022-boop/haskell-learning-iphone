import Foundation

// MARK: - Pre-Indexed Sendable Hackage Search Engine

public struct PreindexedHackageSearch: Sendable {
    struct CuratedEntry: Sendable {
        let item: HackageSignature
        let searchUTF8: [UInt8]
        let normalizedSigUTF8: [UInt8]
        let canonicalTypes: [HoogleCanonicalType]

        init(
            item: HackageSignature,
            searchUTF8: [UInt8],
            normalizedSigUTF8: [UInt8],
            canonicalTypes: [HoogleCanonicalType]
        ) {
            self.item = item
            self.searchUTF8 = searchUTF8
            self.normalizedSigUTF8 = normalizedSigUTF8
            self.canonicalTypes = canonicalTypes
        }
    }

    struct IndexSignatureEntry: Sendable {
        let item: HackageIndexSignature
        let symbolBare: String
        let symbolLower: String
        let symbolBareLower: String
        let kindLower: String
        let searchUTF8: [UInt8]
        let normalizedSigUTF8: [UInt8]
        let canonicalType: HoogleCanonicalType?
        let packagePriority: Int

        init(
            item: HackageIndexSignature,
            symbolBare: String,
            symbolLower: String,
            symbolBareLower: String,
            kindLower: String,
            searchUTF8: [UInt8],
            normalizedSigUTF8: [UInt8],
            canonicalType: HoogleCanonicalType?,
            packagePriority: Int
        ) {
            self.item = item
            self.symbolBare = symbolBare
            self.symbolLower = symbolLower
            self.symbolBareLower = symbolBareLower
            self.kindLower = kindLower
            self.searchUTF8 = searchUTF8
            self.normalizedSigUTF8 = normalizedSigUTF8
            self.canonicalType = canonicalType
            self.packagePriority = packagePriority
        }
    }

    struct IndexPackageEntry: Sendable {
        let item: HackageIndexPackage
        let categoryLower: String
        let searchUTF8: [UInt8]

        init(
            item: HackageIndexPackage,
            categoryLower: String,
            searchUTF8: [UInt8]
        ) {
            self.item = item
            self.categoryLower = categoryLower
            self.searchUTF8 = searchUTF8
        }
    }

    let curatedSignatures: [CuratedEntry]
    let indexSignatures: [IndexSignatureEntry]
    let indexPackages: [IndexPackageEntry]

    init(
        curatedSignatures: [CuratedEntry],
        indexSignatures: [IndexSignatureEntry],
        indexPackages: [IndexPackageEntry]
    ) {
        self.curatedSignatures = curatedSignatures
        self.indexSignatures = indexSignatures
        self.indexPackages = indexPackages
    }

    public static let empty = PreindexedHackageSearch(
        curatedSignatures: [],
        indexSignatures: [],
        indexPackages: []
    )

    static func buildCuratedEntries(from signatures: [HackageSignature]) -> [CuratedEntry] {
        var result: [CuratedEntry] = []
        result.reserveCapacity(signatures.count)
        for sig in signatures {
            let text = "\(sig.name) \(sig.module) \(sig.signature) \(sig.summary) \(sig.category)".lowercased()
            let normSig = normalizeTypeQuery("\(sig.name) :: \(sig.signature)")
            let canonicals = HoogleTypeCanonicalizer.canonicalizeAll(from: sig.signature)
            result.append(
                CuratedEntry(
                    item: sig,
                    searchUTF8: Array(text.utf8),
                    normalizedSigUTF8: Array(normSig.utf8),
                    canonicalTypes: canonicals
                )
            )
        }
        return result
    }

    static func buildIndexSignatureEntries(from signatures: [HackageIndexSignature]) -> [IndexSignatureEntry] {
        var result: [IndexSignatureEntry] = []
        result.reserveCapacity(signatures.count)
        for sig in signatures {
            let text = "\(sig.symbolName) \(sig.typeSignature) \(sig.moduleName) \(sig.packageName) \(sig.docSummary ?? "")".lowercased()
            let normSig = normalizeTypeQuery("\(sig.symbolName) :: \(sig.typeSignature)")
            let canonical = sig.typeSignature.isEmpty ? nil : HoogleTypeCanonicalizer.canonicalize(sig.typeSignature)
            let priority: Int
            if sig.packageName == "base" {
                if sig.moduleName == "Prelude" {
                    priority = 300
                } else if sig.moduleName == "Data.List" || sig.moduleName == "Control.Monad"
                            || sig.moduleName == "Data.Foldable" || sig.moduleName == "Data.Traversable"
                            || sig.moduleName == "Data.Maybe" || sig.moduleName == "Data.Either"
                            || sig.moduleName == "Data.Functor" || sig.moduleName == "Control.Applicative" {
                    priority = 240
                } else {
                    priority = 180
                }
            } else if sig.packageName == "containers" || sig.packageName == "text" || sig.packageName == "mtl"
                        || sig.packageName == "transformers" || sig.packageName == "bytestring"
                        || sig.packageName == "vector" || sig.packageName == "stm" {
                priority = 90
            } else {
                priority = 20
            }
            let kindBonus = sig.kind == "function" ? 15 : ((sig.kind == "class" || sig.kind == "typeclass") ? 10 : 0)
            let symBare: String = {
                let s = sig.symbolName
                if s.count >= 2 && s.first == "(" && s.last == ")" {
                    let inner = String(s.dropFirst().dropLast())
                    if !inner.isEmpty && !inner.contains(" ") { return inner }
                }
                return s
            }()
            result.append(
                IndexSignatureEntry(
                    item: sig,
                    symbolBare: symBare,
                    symbolLower: sig.symbolName.lowercased(),
                    symbolBareLower: symBare.lowercased(),
                    kindLower: sig.kind.lowercased(),
                    searchUTF8: Array(text.utf8),
                    normalizedSigUTF8: Array(normSig.utf8),
                    canonicalType: canonical,
                    packagePriority: priority + kindBonus
                )
            )
        }
        return result
    }

    static func buildIndexPackageEntries(from packages: [HackageIndexPackage]) -> [IndexPackageEntry] {
        var result: [IndexPackageEntry] = []
        result.reserveCapacity(packages.count)
        for pkg in packages {
            let text = "\(pkg.name) \(pkg.synopsis) \(pkg.category)".lowercased()
            result.append(
                IndexPackageEntry(
                    item: pkg,
                    categoryLower: pkg.category.lowercased(),
                    searchUTF8: Array(text.utf8)
                )
            )
        }
        return result
    }

    /// Normalizes Haskell type signatures and queries by lowercasing, collapsing internal whitespace,
    /// and stripping excess spaces around `->`, `=>`, `::`, `(`, `)`, `[`, `]`, and `,`.
    /// Examples:
    /// - `"(a -> b) -> [a] -> [b]"` and `"(a->b)->[a]->[b]"` both normalize to `"(a->b)->[a]->[b]"`.
    /// - `"Monad m => m a"` and `"Monad m=>m a"` both normalize to `"monad m=>m a"`.
    public static func normalizeTypeQuery(_ raw: String) -> String {
        let bytes = Array(raw.lowercased().utf8)
        guard !bytes.isEmpty else { return "" }

        // Single-pass UTF-8 byte normalization (zero regex overhead across 13,336 signatures).
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        let count = bytes.count
        var i = 0
        var pendingSpace = false

        @inline(__always)
        func isWhitespace(_ b: UInt8) -> Bool {
            b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D
        }

        @inline(__always)
        func isSinglePunct(_ b: UInt8) -> Bool {
            b == 0x28 /* ( */ || b == 0x29 /* ) */ || b == 0x5B /* [ */ || b == 0x5D /* ] */ || b == 0x2C /* , */
        }

        @inline(__always)
        func isTwoByteOp(at idx: Int) -> Bool {
            guard idx + 1 < count else { return false }
            let a = bytes[idx]
            let b = bytes[idx + 1]
            return (a == 0x2D && b == 0x3E) // ->
                || (a == 0x3D && b == 0x3E) // =>
                || (a == 0x3A && b == 0x3A) // ::
        }

        var lastWasSyntaxToken = true

        while i < count {
            let b = bytes[i]
            if isWhitespace(b) {
                pendingSpace = true
                i += 1
                continue
            }

            if isTwoByteOp(at: i) {
                pendingSpace = false
                out.append(bytes[i])
                out.append(bytes[i + 1])
                lastWasSyntaxToken = true
                i += 2
                continue
            }

            if isSinglePunct(b) {
                pendingSpace = false
                out.append(b)
                lastWasSyntaxToken = true
                i += 1
                continue
            }

            if pendingSpace && !lastWasSyntaxToken && !out.isEmpty {
                out.append(0x20)
            }
            pendingSpace = false
            out.append(b)
            lastWasSyntaxToken = false
            i += 1
        }

        return String(decoding: out, as: UTF8.self)
    }

    /// Allocation-free UTF-8 byte-scan matcher supporting exact substring matching,
    /// arrow/punctuation-normalized type-signature matching, and multi-token queries.
    /// UTF-8 is self-synchronizing, so direct byte scanning works accurately for both ASCII and CJK queries
    /// with zero redundant `String` storage.
    struct QueryMatcher {
        let isEmpty: Bool
        let rawUTF8: [UInt8]
        let normalizedSigNeedle: [UInt8]?
        let tokenNeedles: [[UInt8]]

        init(query: String) {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed.isEmpty {
                self.isEmpty = true
                self.rawUTF8 = []
                self.normalizedSigNeedle = nil
                self.tokenNeedles = []
            } else {
                self.isEmpty = false
                let rawBytes = Array(trimmed.utf8)
                self.rawUTF8 = rawBytes

                let normalized = PreindexedHackageSearch.normalizeTypeQuery(trimmed)
                let normBytes = Array(normalized.utf8)
                let hasTypeSyntax = trimmed.contains("->")
                    || trimmed.contains("=>")
                    || trimmed.contains("::")
                    || trimmed.contains("(")
                    || trimmed.contains(")")
                    || trimmed.contains("[")
                    || trimmed.contains("]")
                self.normalizedSigNeedle = (hasTypeSyntax || normBytes != rawBytes) ? normBytes : nil

                let parts = trimmed.split(whereSeparator: \.isWhitespace)
                if parts.count >= 2 && !hasTypeSyntax {
                    self.tokenNeedles = parts.map { Array($0.utf8) }
                } else {
                    self.tokenNeedles = []
                }
            }
        }

        @inline(__always)
        func matches(utf8 haystack: [UInt8], normalizedSigUTF8: [UInt8]?) -> Bool {
            if isEmpty { return true }
            if Self.containsBytes(rawUTF8, in: haystack) {
                return true
            }
            if let normNeedle = normalizedSigNeedle, let normSig = normalizedSigUTF8,
               Self.containsBytes(normNeedle, in: normSig) {
                return true
            }
            if !tokenNeedles.isEmpty {
                for token in tokenNeedles {
                    if !Self.containsBytes(token, in: haystack) {
                        return false
                    }
                }
                return true
            }
            return false
        }

        @inline(__always)
        static func containsBytes(_ needle: [UInt8], in haystack: [UInt8]) -> Bool {
            let needleCount = needle.count
            let haystackCount = haystack.count
            guard needleCount > 0 else { return true }
            guard needleCount <= haystackCount else { return false }

            let firstByte = needle[0]
            let lastStart = haystackCount - needleCount

            return haystack.withUnsafeBufferPointer { hBuf in
                needle.withUnsafeBufferPointer { nBuf in
                    guard let hBase = hBuf.baseAddress, let nBase = nBuf.baseAddress else { return false }
                    var i = 0
                    while i <= lastStart {
                        if hBase[i] == firstByte {
                            var j = 1
                            while j < needleCount && hBase[i + j] == nBase[j] {
                                j += 1
                            }
                            if j == needleCount {
                                return true
                            }
                        }
                        i += 1
                    }
                    return false
                }
            }
        }
    }
}

final class HackageSearchIndexBox: @unchecked Sendable {
    private let lock = NSLock()
    private var current: PreindexedHackageSearch = .empty

    init() {}

    func snapshot() -> PreindexedHackageSearch {
        lock.lock()
        let copy = current
        lock.unlock()
        return copy
    }

    func updateCurated(_ curated: [PreindexedHackageSearch.CuratedEntry]) {
        lock.lock()
        current = PreindexedHackageSearch(
            curatedSignatures: curated,
            indexSignatures: current.indexSignatures,
            indexPackages: current.indexPackages
        )
        lock.unlock()
    }

    func updateFullIndex(
        signatures: [PreindexedHackageSearch.IndexSignatureEntry],
        packages: [PreindexedHackageSearch.IndexPackageEntry]
    ) {
        lock.lock()
        current = PreindexedHackageSearch(
            curatedSignatures: current.curatedSignatures,
            indexSignatures: signatures,
            indexPackages: packages
        )
        lock.unlock()
    }
}
