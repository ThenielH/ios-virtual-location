import Foundation

/// Where PinLock keeps its pairing keys, WireGuard keys, config, and Developer Disk Image cache.
///
/// Everything lives in `Application Support/PinLockData`, which is private to the app: it is not
/// shown in the Files app, Finder/iTunes File Sharing, or "Open in Place", and it is excluded from
/// iCloud/computer backups (a pairing record grants trusted-host access to this iPhone).
///
/// `Documents/PinLockData` is only an *inbox*: PinLock-Setup can write into an app's Documents
/// folder over USB (HouseArrest), so it drops `rp_pairing.plist` there. The app validates that file,
/// moves it into private storage, and deletes the exposed copy.
enum PinLockDataStorage {
    static let maxPairingFileBytes = 1024 * 1024
    static let pushedPairingFileName = "rp_pairing.plist"

    /// Documents folder used by PinLock ≤ 1.0.6 for all data, and by PinLock-Setup as its push target.
    static var documentsInboxDirectory: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("PinLockData", isDirectory: true)
    }

    static var pushedPairingFileURL: URL? {
        documentsInboxDirectory?.appendingPathComponent(pushedPairingFileName)
    }

    /// Creates the private data directory (excluded from backups) and moves data that older
    /// versions stored in the user-visible Documents folder.
    static func preparePrivateDataDirectory() -> URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        var dir = base.appendingPathComponent("PinLockData", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)

        migrateLegacyDocumentsData(into: dir)
        return dir
    }

    /// Reads at most `maxPairingFileBytes + 1` bytes so a huge file picked by mistake can't
    /// exhaust memory. Returns `nil` if the file is empty, unreadable, or too large.
    static func readPairingFile(at url: URL) throws -> Data? {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: maxPairingFileBytes + 1) ?? Data()
        guard !data.isEmpty, data.count <= maxPairingFileBytes else { return nil }
        return data
    }

    static func removeInboxDirectoryIfEmpty() {
        let fm = FileManager.default
        guard let inbox = documentsInboxDirectory,
              let items = try? fm.contentsOfDirectory(atPath: inbox.path),
              items.allSatisfy({ $0 == ".DS_Store" })
        else { return }
        try? fm.removeItem(at: inbox)
    }

    private static func migrateLegacyDocumentsData(into dir: URL) {
        let fm = FileManager.default
        guard let legacy = documentsInboxDirectory,
              let items = try? fm.contentsOfDirectory(at: legacy, includingPropertiesForKeys: nil)
        else { return }

        // rp_pairing.plist is left for the inbox step, which validates it before installing it.
        for item in items where item.lastPathComponent != pushedPairingFileName {
            let dest = dir.appendingPathComponent(item.lastPathComponent)
            if fm.fileExists(atPath: dest.path) {
                // The private copy is authoritative; just remove the exposed duplicate.
                try? fm.removeItem(at: item)
            } else if (try? fm.moveItem(at: item, to: dest)) != nil {
                // Older versions wrote keys/config world-readable (0644); tighten on the way in.
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: dest.path, isDirectory: &isDir), !isDir.boolValue {
                    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dest.path)
                }
            }
        }
        removeInboxDirectoryIfEmpty()
    }
}
