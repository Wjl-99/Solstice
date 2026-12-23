import Foundation

enum ClassicalTrack: String, CaseIterable, Identifiable {
    case gymnopedie = "winter_night_gymnopedie"
    case gnossienne = "winter_day_snow"
    case liebestraum = "golden_hour_liebestraum"
    case nocturne = "night_chopin_nocturne"
    case clair = "summer_night_clair_de_lune"
    case arabesque = "spring_day_arabesque"
    case traumerei = "day_schumann_traumerei"
    case nutcracker = "special_christmas_nutcracker"
    case odeToJoy = "special_newyear_ode_to_joy"

    var id: String { rawValue }
    var slug: String { rawValue }
    var info: (title:String, chinese:String, composer:String, bpm:Double, mood:String) {
        switch self {
        case .gymnopedie: return ("Gymnopédie No. 1", "裸体舞曲第一号", "Erik Satie", 68, "冬夜、冬季蓝调")
        case .gnossienne: return ("Gnossienne No. 1", "玄秘曲第一号", "Erik Satie", 76, "冬日及冬季黄昏")
        case .liebestraum: return ("Liebestraum No. 3", "爱之梦第三首", "Franz Liszt", 84, "春夏秋黄金时刻 / 纪念日")
        case .nocturne: return ("Nocturne in E-flat Major, Op. 9 No. 2", "降 E 大调夜曲", "Frédéric Chopin", 60, "春秋夜及蓝调")
        case .clair: return ("Clair de Lune", "月光", "Claude Debussy", 50, "夏夜及蓝调")
        case .arabesque: return ("Arabesque No. 1", "第一号阿拉伯风格曲", "Claude Debussy", 78, "春季日间")
        case .traumerei: return ("Träumerei, Op. 15 No. 7", "梦幻曲", "Robert Schumann", 54, "夏秋日间")
        case .nutcracker: return ("Dance of the Sugar Plum Fairy", "胡桃夹子 · 糖梅仙子之舞", "Pyotr Tchaikovsky", 56, "平安夜与圣诞节限定")
        case .odeToJoy: return ("Ode to Joy (Gentle Piano)", "欢乐颂（柔版钢琴）", "Ludwig van Beethoven", 68, "跨年夜与元旦限定")
        }
    }
}

enum MusicSelectionEngine {
    static func track(for state: AtmosphereState) -> ClassicalTrack {
        // Special-day exclusive repertoire takes priority over everyday seasonal playback.
        switch state.specialDay.kind {
        case .christmas:
            return .nutcracker
        case .newYear:
            return .odeToJoy
        case .anniversary:
            return .liebestraum
        case .none, .solsticeOrEquinox, .valentine:
            break
        }
        let night = state.phase == "Night" || state.phase == "Blue Hour"
        if state.season == .winter { return night ? .gymnopedie : .gnossienne }
        if state.phase == "Golden Hour" { return .liebestraum }
        if night { return state.season == .summer ? .clair : .nocturne }
        return state.season == .spring ? .arabesque : .traumerei
    }
}

struct Recording: Equatable {
    let url: URL
    let modified: Date?
    let size: Int?
    let inode: Int?
}

struct MusicLibrary {
    let folder: URL
    static let formats = ["m4a","mp3","wav","flac","aiff"]
    static let user = MusicLibrary(folder: FileManager.default.urls(for:.applicationSupportDirectory,
        in:.userDomainMask)[0].appendingPathComponent("Solstice/Audio",isDirectory:true))

    func prepare() throws {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        var url = folder.appendingPathComponent("README.txt")
        if (try? String(contentsOf:url))?.contains("spring_day_morning.m4a") == true {
            // Keep older guides intact, including any user annotations.
            url = folder.appendingPathComponent("README-LiveGallery.txt")
        }
        guard !FileManager.default.fileExists(atPath:url.path) else { return }
        let songs = ClassicalTrack.allCases.map {
            "\($0.info.mood)  ·  \($0.info.composer)《\($0.info.chinese)》\n\($0.slug).m4a"
        }
        let intro = """
        Solstice  ·  自定义配乐

        将自己的录音按下表命名，直接放在此目录。扩展名可换为 mp3、wav、flac 或 aiff。
        同名时依次优先 m4a、mp3、wav、flac、aiff。缺少录音时保持安静。
        文件只在本机播放。请使用你有权使用的录音。

        """
        try (intro + songs.joined(separator:"\n\n")).write(to:url,atomically:true,encoding:.utf8)
    }

    func recordings(for track: ClassicalTrack) -> [Recording] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey,.contentModificationDateKey,.fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at:folder,
                    includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)) ?? []
        let preferred = (try? String(contentsOf:folder.appendingPathComponent("."+track.slug+".preferred"))) ?? ""
        let formats = Self.formats.sorted { $0 == preferred && $1 != preferred }
        var matches: [Recording] = formats.compactMap { ext in
            let name = track.slug+"."+ext
            guard let file = urls.first(where: { $0.lastPathComponent.lowercased() == name }),
                  let values = try? file.resourceValues(forKeys:keys), values.isRegularFile == true else { return nil }
            let attrs = try? FileManager.default.attributesOfItem(atPath:file.path)
            return Recording(url:file,modified:values.contentModificationDate,size:values.fileSize,
                             inode:attrs?[.systemFileNumber] as? Int)
        }
        let publicFile = folder.appendingPathComponent("Collection/"+track.slug+".mp3")
        if let attrs = try? FileManager.default.attributesOfItem(atPath:publicFile.path) {
            matches.append(Recording(url:publicFile,modified:attrs[.modificationDate] as? Date,
                                     size:attrs[.size] as? Int,inode:attrs[.systemFileNumber] as? Int))
        }
        return matches
    }

    func importFile(_ url: URL, for track: ClassicalTrack) throws {
        let ext = url.pathExtension.lowercased()
        guard Self.formats.contains(ext) else { throw SoundError.invalidAudio }
        try prepare()
        let target = folder.appendingPathComponent(track.slug+"."+ext)
        let fm = FileManager.default
        let temp = folder.appendingPathComponent("."+UUID().uuidString+"."+ext)
        defer { try? fm.removeItem(at:temp) }
        try fm.copyItem(at:url,to:temp)
        _ = try AudioVoice.probe(temp)
        if fm.fileExists(atPath:target.path) {
            _ = try fm.replaceItemAt(target,withItemAt:temp,backupItemName:"backup-"+UUID().uuidString+"."+ext,options:.withoutDeletingBackupItem)
        } else { try fm.moveItem(at:temp,to:target) }
        try ext.write(to:folder.appendingPathComponent("."+track.slug+".preferred"),atomically:true,encoding:.utf8)
    }
}
