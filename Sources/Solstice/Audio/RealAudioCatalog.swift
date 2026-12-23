import Foundation
import CryptoKit

struct RealAudioCatalog: Codable, Identifiable {
    let id, title, credit, license, sha256: String
    let source, url: URL
    var isArt: Bool { id == "monet" }
    var destination: URL {
        isArt ? GalleryManager.shared.monet :
            MusicLibrary.user.folder.appendingPathComponent("Collection/"+id+".mp3")
    }
    static func read(_ url: URL) throws -> [Self] {
        let items = try JSONDecoder().decode([Self].self,from:Data(contentsOf:url))
        guard !items.isEmpty, Set(items.map(\.id)).count == items.count,
              items.allSatisfy({ ($0.isArt || ClassicalTrack(rawValue:$0.id) != nil)
                && $0.url.scheme == "https" && $0.url.host == "upload.wikimedia.org"
                && $0.url.pathExtension.lowercased() == ($0.isArt ? "jpg" : "mp3")
                && $0.sha256.count == 64 }) else { throw URLError(.badServerResponse) }
        return items
    }
    static let items: [Self] = {
        let url = Bundle.main.url(forResource:"manifest",withExtension:"json")
            ?? Bundle.module.url(forResource:"manifest",withExtension:"json")
        return url.flatMap { try? read($0) } ?? []
    }()

    func valid(_ file: URL) -> Bool {
        guard let data = try? Data(contentsOf:file,options:.mappedIfSafe),
              SHA256.hash(data:data).map({String(format:"%02x",$0)}).joined() == sha256 else { return false }
        if isArt { return (try? GalleryManager.decode(file,limit:512)) != nil }
        return (try? AudioVoice.probe(file)) != nil
    }
}
