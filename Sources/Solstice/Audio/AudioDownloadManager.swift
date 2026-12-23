import Foundation
import Combine

enum MediaTransfer {
    // Reuse completed, validated assets. URLSession resume data is scoped to one checksum.
    static func fetch(_ item:RealAudioCatalog) async throws {
        let fm = FileManager.default, target = item.destination
        if item.valid(target) { return }
        let folder = target.deletingLastPathComponent()
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        let checkpoint = folder.appendingPathComponent("."+item.sha256+".resume")
        let session = URLSession.shared
        let result: (URL, URLResponse)
        do {
            if let resume = try? Data(contentsOf:checkpoint) {
                try? fm.removeItem(at:checkpoint)
                result = try await session.download(resumeFrom:resume)
            } else {
                result = try await session.download(from:item.url)
            }
        } catch {
            if let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                try? data.write(to:checkpoint,options:.atomic)
            }
            throw error
        }
        let (tmp,response) = result
        defer { try? fm.removeItem(at:tmp) }
        guard let code = (response as? HTTPURLResponse)?.statusCode, [200,206].contains(code)
        else { throw URLError(.badServerResponse) }
        let staged = folder.appendingPathComponent("."+UUID().uuidString+"."+target.pathExtension)
        try fm.moveItem(at:tmp,to:staged)
        defer { try? fm.removeItem(at:staged) }
        guard item.valid(staged) else { throw URLError(.cannotDecodeContentData) }
        if fm.fileExists(atPath:target.path) {
            _ = try fm.replaceItemAt(target,withItemAt:staged)
        } else { try fm.moveItem(at:staged,to:target) }
    }

    static func run(_ items:[RealAudioCatalog], progress: @Sendable (Int,String) async -> Void) async throws {
        guard !items.isEmpty else { throw URLError(.fileDoesNotExist) }
        var failed = [String]()
        for (index,item) in items.enumerated() {
            await progress(index,item.title)
            do { try await fetch(item) }
            catch { failed.append(item.title+" · "+error.localizedDescription) }
        }
        if !failed.isEmpty {
            throw NSError(domain:"Solstice",code:1,userInfo:[NSLocalizedDescriptionKey:failed.joined(separator:"\n")])
        }
    }
}

@MainActor final class AudioDownloadManager: ObservableObject {
    static let shared = AudioDownloadManager()
    @Published var progress: Double?
    @Published var status = ""
    func start(artOnly:Bool = false, finished:@escaping () -> Void) {
        guard progress == nil else { return }
        progress = 0
        let items = RealAudioCatalog.items.filter { $0.isArt == artOnly }
        Task {
            do {
                try await MediaTransfer.run(items) { index,title in
                    await MainActor.run {
                        self.progress = Double(index)/Double(items.count)
                        self.status = "\(index+1)/\(items.count) · "+title
                    }
                }
                status = "已校验 \(items.count) 项"
            } catch { status = "未完成，点击重试 · "+error.localizedDescription }
            progress = nil
            finished()
        }
    }
}
