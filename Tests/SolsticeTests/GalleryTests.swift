import Foundation
import Testing
@testable import Solstice

struct GalleryTests {
    @Test func seasonsAndMissingArtwork() throws {
        let id = UUID().uuidString
        let prefs = UserDefaults(suiteName:id)!
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            try? FileManager.default.removeItem(at:folder)
            prefs.removePersistentDomain(forName:id)
        }
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let store = GalleryManager(defaults:prefs,folder:folder)
        #expect(store.scene == .alpine)
        store.scene = .nordic
        #expect(store.resolve(.winter).scene == .nordic)
        store.scene = .european
        #expect(store.resolve(.summer).scene == .alpine)
        var state = AtmosphereState(yearProgress:0.3,dayProgress:0.5)
        state.gallery = .alpine
        let image = try SceneArtworkRenderer().render(state,width:160,height:100)
        let url = folder.appendingPathComponent("test.png")
        try writePNG(image,to:url)
        try store.install([url])
        #expect(store.resolve(.winter).image == store.resolve(.spring).image)
        try store.install(Array(repeating:url,count:4))
        let persisted = GalleryManager(defaults:UserDefaults(suiteName:id)!,folder:folder)
        #expect(persisted.scene == .custom)
        #expect(persisted.images.count == 4)
        #expect(persisted.resolve(.winter).image == store.images.last)
        #expect(persisted.resolve(.autumn).image == store.images[2])
        state.gallery = persisted.resolve(.spring)
        let rendered = try SceneArtworkRenderer().render(state,width:100,height:100)
        #expect(rendered.width == 100)
        try FileManager.default.removeItem(at:store.images[3])
        #expect(persisted.resolve(.winter).scene == .alpine)
        #expect(persisted.resolve(.summer).scene == .custom)
        #expect(throws: (any Error).self) { try store.install([url,url]) }
        #expect(store.images.count == 4)
    }

    @Test func continuousColour() {
        func grade(_ hour:Double) -> SIMD4<Float> {
            GalleryScene.european.grade(AtmosphereState(yearProgress:0.22,dayProgress:hour/24))
        }
        #expect(grade(6).x > grade(12).x)
        #expect(grade(18).x > grade(6).x)
        #expect(grade(12).z == 1 && grade(12).w == 0)
        #expect(grade(0).w == 1 && grade(0) == grade(24))
        for m in 0..<1440 {
            let a = grade(Double(m)/60), b = grade(Double(m+1)/60)
            #expect(abs(a.x-b.x) < 0.02 && abs(a.w-b.w) < 0.02)
        }
    }
}
