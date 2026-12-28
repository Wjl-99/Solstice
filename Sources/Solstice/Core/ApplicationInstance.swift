import AppKit
import Darwin
import OSLog

/// A process-lifetime advisory lock closes the race between simultaneous
/// LaunchServices, session restoration and login launches. Never unlink a
/// live lock file: a second opener could otherwise lock a different inode.
final class ApplicationInstance {
    private let descriptor: Int32
    init?(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lock = directory.appendingPathComponent("application.lock")
        let fd = open(lock.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            let code = errno
            close(fd)
            if code == EWOULDBLOCK { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        descriptor = fd
    }

    deinit { close(descriptor) }

    @MainActor private static var lease: ApplicationInstance?
    @MainActor static func acquire() -> Bool {
        if lease != nil { return true }
        let log = Logger(subsystem:"studio.solstice.wallpaper", category:"Startup")
        let directory = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("Solstice")
        do {
            lease = try ApplicationInstance(directory:directory)
            guard lease != nil else {
                log.info("Another Solstice process owns the desktop session")
                return false
            }
            return true
        } catch {
            // Still allow startup with read-only preferences; prefer the oldest running copy.
            log.error("Cannot acquire process lock: \(error.localizedDescription)")
            return !NSRunningApplication.runningApplications(withBundleIdentifier:"studio.solstice.wallpaper")
                .contains { !$0.isTerminated && $0.processIdentifier != getpid() }
        }
    }
}
