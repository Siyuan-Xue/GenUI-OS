import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum Photo {
    /// 能从文件里放进来的格式。
    public static let types: [UTType] = [.heic, .heif, .jpeg, .png]
    /// 比这还大的文件不读。平时的照片只有几 MB;发出去之前都会缩小,离两家的上限很远
    /// (单张:Claude 10 MB,DeepSeek 32 MB;2026-12-24 查看两家的 Vision 文档)。
    public static let largestFile = 50_000_000

    public enum Problem: Error, Equatable { case unreadable, tooLarge }

    /// 读一个照片文件,处理成可以发出去的样子。
    public static func open(_ file: URL) throws(Problem) -> Data {
        let isScoped = file.startAccessingSecurityScopedResource()
        defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw .unreadable }
        guard size <= largestFile else { throw .tooLarge }
        // 看内容,不看文件名。
        guard let data = try? Data(contentsOf: file), let type = type(of: data), types.contains(where: type.conforms) else { throw .unreadable }
        return try open(data)
    }

    /// 粘贴或拖进来的一张图。
    public static func open(_ data: Data) throws(Problem) -> Data {
        guard data.count <= largestFile else { throw .tooLarge }
        guard let photo = prepared(data) else { throw .unreadable }
        return photo
    }

    private static func type(of data: Data) -> UTType? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap(CGImageSourceGetType).flatMap { UTType($0 as String) }
    }

    /// 发出去之前缩小、重新存成 JPEG。拍摄地点、时间、机型这些附带的信息都不留。
    public static func prepared(_ data: Data, longest: Int = 1024) -> Data? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: longest]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let result = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(target) ? result as Data : nil
    }
}
