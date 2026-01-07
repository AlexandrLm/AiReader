
import Foundation

import zlib

class ZipUtils {
    
    /// Unzips a file at sourceURL to a destination directory
    static func unzip(sourceURL: URL, destinationURL: URL) -> Bool {
        guard let data = try? Data(contentsOf: sourceURL) else { return false }
        return unzipData(data, to: destinationURL)
    }
    
    private static func unzipData(_ data: Data, to directory: URL) -> Bool {
        let signature: UInt32 = 0x04034b50
        var offset = 0
        let fileManager = FileManager.default
        
        while offset < data.count {
            // Check bounds for minimum header
            guard offset + 30 <= data.count else { break }
            
            // Extract fields safely
            let sig = readUInt32(from: data, offset: offset)
            if sig != signature { break } // Likely central directory reached
            
            let compressionMethod = readUInt16(from: data, offset: offset + 8)
            let compressedSize = readUInt32(from: data, offset: offset + 18)
            let fileNameLength = readUInt16(from: data, offset: offset + 26)
            let extraFieldLength = readUInt16(from: data, offset: offset + 28)
            
            let nameOffset = offset + 30
            guard nameOffset + Int(fileNameLength) <= data.count else { break }
            
            let nameData = data.subdata(in: nameOffset..<nameOffset + Int(fileNameLength))
            guard let fileName = String(data: nameData, encoding: .utf8) else {
                let skip = 30 + Int(fileNameLength) + Int(extraFieldLength) + Int(compressedSize)
                offset += skip
                continue
            }
            
            let dataOffset = nameOffset + Int(fileNameLength) + Int(extraFieldLength)
            let nextOffset = dataOffset + Int(compressedSize)
            guard nextOffset <= data.count else { break }
            
            // Prepare Target
            let targetURL = directory.appendingPathComponent(fileName)
            
            if fileName.hasSuffix("/") {
                try? fileManager.createDirectory(at: targetURL, withIntermediateDirectories: true)
            } else {
                let parentDir = targetURL.deletingLastPathComponent()
                try? fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)
                
                let fileDataStart = dataOffset
                let fileDataEnd = dataOffset + Int(compressedSize)
                let chunk = data.subdata(in: fileDataStart..<fileDataEnd)
                
                var decompressedData: Data?
                
                if compressionMethod == 0 {
                    // Stored
                    decompressedData = chunk
                } else if compressionMethod == 8 {
                    // Deflate
                    decompressedData = chunk.inflate()
                }
                
                if let finalData = decompressedData {
                    try? finalData.write(to: targetURL)
                }
            }
            
            offset = nextOffset
        }
        
        return true
    }
    
    private static func readUInt16(from data: Data, offset: Int) -> UInt16 {
        var value: UInt16 = 0
        let end = offset + 2
        if end <= data.count {
            _ = withUnsafeMutableBytes(of: &value) {
                data.copyBytes(to: $0, from: offset..<end)
            }
        }
        return UInt16(littleEndian: value)
    }
    
    private static func readUInt32(from data: Data, offset: Int) -> UInt32 {
        var value: UInt32 = 0
        let end = offset + 4
        if end <= data.count {
            _ = withUnsafeMutableBytes(of: &value) {
                data.copyBytes(to: $0, from: offset..<end)
            }
        }
        return UInt32(littleEndian: value)
    }
}

// MARK: - Data Extension for Deflate
extension Data {
    /// Initial value for Adler32
    /// Z_NULL is 0, but for stream init we use default.
    
    // Minimal zlib wrapper
    func inflate() -> Data? {
        guard !self.isEmpty else { return Data() }
        
        var stream = z_stream()
        var status: Int32
        
        // Initialize stream for reading raw deflate (windowBits = -15)
        // 15 is standard window size, negative value suppresses zlib header/trailer checking
        status = inflateInit2_(&stream, -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { return nil }
        
        let data = self
        var output = Data(capacity: self.count * 2)
        
        data.withUnsafeBytes { (inputBuffer: UnsafeRawBufferPointer) in
            // Must use a mutable pointer for next_in
            // We use a trick to cast, or just use `UnsafeMutablePointer(mutating: ...)` if we had a mutable data
            // Since `self` is immutable here, we copy? `var data = self` is already done.
            // But `withUnsafeBytes` gives UnsafeRawBufferPointer. We need UnsafeBytePointer.
            
            if let baseAddress = inputBuffer.baseAddress {
                stream.next_in = UnsafeMutablePointer(mutating: baseAddress.assumingMemoryBound(to: Bytef.self))
            } else {
                stream.next_in = nil
            }
            stream.avail_in = uInt(inputBuffer.count)
            
            var outputBuffer = [UInt8](repeating: 0, count: 65536)
            
            repeat {
                stream.next_out = UnsafeMutablePointer(&outputBuffer)
                stream.avail_out = uInt(outputBuffer.count)
                
                status = zlib.inflate(&stream, Z_NO_FLUSH)
                
                if status == Z_OK || status == Z_STREAM_END {
                    let count = outputBuffer.count - Int(stream.avail_out)
                    output.append(outputBuffer, count: count)
                }
            } while status == Z_OK
        }
        
        inflateEnd(&stream)
        
        guard status == Z_STREAM_END else { return nil }
        return output
    }
}
