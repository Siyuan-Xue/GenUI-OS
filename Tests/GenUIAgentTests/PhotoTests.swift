import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import GenUIAgent

/// 一张随手画的图,可以带上拍摄地点。
func samplePhoto(_ type: UTType = .jpeg, width: Int = 64, height: Int = 48, properties: [CFString: Any] = [:]) throws -> Data {
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(red: 0.6, green: 0.7, blue: 0.8, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let data = NSMutableData(), image = try #require(context.makeImage())
    let target = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(target, image, properties as CFDictionary)
    #expect(CGImageDestinationFinalize(target))
    return data as Data
}

@Suite("照片")
struct PhotoTests {
    private func file(_ data: Data, _ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)-\(name)")
        try data.write(to: url)
        return url
    }

    private func properties(_ data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test("HEIC、JPEG、PNG 都能放,发出去的都是缩小过的 JPEG", arguments: [UTType.heic, .jpeg, .png])
    func formats(type: UTType) throws {
        let url = try file(samplePhoto(type, width: 3000, height: 1500), "photo")
        defer { try? FileManager.default.removeItem(at: url) }
        let photo = try Photo.open(url)
        #expect(photo.starts(with: [0xFF, 0xD8, 0xFF]))
        let size = try properties(photo)
        #expect(size[kCGImagePropertyPixelWidth] as? Int == 1024)
        #expect(size[kCGImagePropertyPixelHeight] as? Int == 512)
    }

    @Test("拍摄地点、时间和机型不发出去")
    func strips() throws {
        let taken = try samplePhoto(properties: [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 30.25, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 120.16, kCGImagePropertyGPSLongitudeRef: "E"],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:24 21:00:00"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Invented Camera"],
        ])
        #expect(try properties(taken)[kCGImagePropertyGPSDictionary] != nil)
        let sent = try Photo.open(taken), left = try properties(sent)
        #expect(left[kCGImagePropertyGPSDictionary] == nil)
        #expect((left[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifDateTimeOriginal] == nil)
        #expect((left[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel] == nil)
        #expect(sent.range(of: Data("Invented Camera".utf8)) == nil)
    }

    @Test("打不开的、不是照片的、太大的,各说各的原因")
    func problems() throws {
        let words = try file(Data("不是照片".utf8), "photo.jpg"), gif = try file(samplePhoto(.gif), "photo.png")
        let huge = try file(Data(), "huge.jpg")
        let handle = try FileHandle(forWritingTo: huge)
        // 只占个位置,不真的写满磁盘。
        try handle.truncate(atOffset: UInt64(Photo.largestFile) + 1)
        try handle.close()
        defer { for url in [words, gif, huge] { try? FileManager.default.removeItem(at: url) } }
        #expect(throws: Photo.Problem.unreadable) { try Photo.open(words) }
        #expect(throws: Photo.Problem.unreadable) { try Photo.open(gif) }
        #expect(throws: Photo.Problem.unreadable) { try Photo.open(URL(filePath: "/nowhere/photo.jpg")) }
        #expect(throws: Photo.Problem.tooLarge) { try Photo.open(huge) }
    }

    @Test("一次最多四张;没有字、只有照片也算一个要求")
    func request() throws {
        let photo = Data([0xFF, 0xD8, 0xFF])
        #expect(ScreenRequest(words: "", photos: Array(repeating: photo, count: 6)).photos.count == ScreenRequest.mostPhotos)
        #expect(!ScreenRequest(words: "  ", photos: [photo]).isEmpty)
        #expect(ScreenRequest(words: " \n").isEmpty)
        let only = try #require(Prompt.messages(for: ScreenRequest(words: "", photos: [photo]), now: .now).last)
        #expect(only.photos == [photo])
        #expect(only.text.contains("A photo is attached"))
        #expect(only.text.contains("no words"))
        let three = try #require(Prompt.messages(for: ScreenRequest(words: "这些能做什么菜", photos: [photo, photo, photo]), now: .now).last)
        #expect(three.photos.count == 3)
        #expect(three.text.contains("3 photos are attached"))
        #expect(!three.text.contains("no words"))
    }
}
