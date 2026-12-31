import AppKit

/// Where saved sketches and recordings go: a CameraTrack folder in Pictures or Music.
enum Library {
    static func folder(in directory: FileManager.SearchPathDirectory) throws -> URL {
        let base = try FileManager.default.url(for: directory, in: .userDomainMask, appropriateFor: nil, create: true)
        // Inside the sandbox this is a link to the real folder.
        let folder = base.resolvingSymlinksInPath().appendingPathComponent("CameraTrack")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func newFile(in directory: FileManager.SearchPathDirectory, name: String, extension ext: String) throws -> URL {
        let stamp = Date.now.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
                                                 timeZone: .current, calendar: .current))
        return try folder(in: directory).appendingPathComponent("\(name) \(stamp).\(ext)")
    }

    @MainActor static func reveal(_ directory: FileManager.SearchPathDirectory) {
        if let url = try? folder(in: directory) { NSWorkspace.shared.open(url) }
    }
}
