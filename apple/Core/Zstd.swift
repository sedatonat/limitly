import CZstd
import Foundation

/// Codex kayıtları (.jsonl.zst) zstd ile sıkıştırılmış; macOS'ta yerleşik çözücü yok.
/// Çözücü Vendor/zstd altında (Zstandard 1.5.7, BSD).
enum Zstd {
    /// Dosyayı parça parça açar ve açılan her parçayı `body`'ye verir.
    /// Codex dosyaya yazarken son çerçeve yarım olabilir: o kısım sessizce atlanır.
    /// Bozuk veri görülürse false döner.
    @discardableResult
    static func stream(_ url: URL, _ body: (UnsafeRawBufferPointer) -> Void) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let ds = ZSTD_createDStream() else { return false }
        defer { ZSTD_freeDStream(ds) }
        ZSTD_initDStream(ds)

        let outSize = ZSTD_DStreamOutSize()
        let out = UnsafeMutableRawPointer.allocate(byteCount: outSize, alignment: 16)
        defer { out.deallocate() }

        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            let ok = chunk.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Bool in
                var input = ZSTD_inBuffer(src: raw.baseAddress, size: raw.count, pos: 0)
                while input.pos < input.size {
                    var output = ZSTD_outBuffer(dst: out, size: outSize, pos: 0)
                    let ret = ZSTD_decompressStream(ds, &output, &input)
                    if ZSTD_isError(ret) != 0 { return false }
                    if output.pos > 0 { body(UnsafeRawBufferPointer(start: out, count: output.pos)) }
                }
                return true
            }
            if !ok { return false }
        }
        // Girdi bitti; çözücüde kalan çıktı varsa boşalt.
        var input = ZSTD_inBuffer(src: nil, size: 0, pos: 0)
        while true {
            var output = ZSTD_outBuffer(dst: out, size: outSize, pos: 0)
            let ret = ZSTD_decompressStream(ds, &output, &input)
            if ZSTD_isError(ret) != 0 { break }
            if output.pos > 0 { body(UnsafeRawBufferPointer(start: out, count: output.pos)) }
            if output.pos < outSize { break }
        }
        return true
    }
}
