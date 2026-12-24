import Foundation

// MARK: - Models

struct DriveInfo: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let path: String
    let totalSpace: Int64
    let freeSpace: Int64
    let isInternal: Bool
    
    var usedSpace: Int64 {
        return totalSpace - freeSpace
    }
    
    var formattedTotal: String {
        return totalSpace.formattedStorageSize()
    }
    
    var formattedFree: String {
        return freeSpace.formattedStorageSize()
    }
    
    var formattedUsed: String {
        return usedSpace.formattedStorageSize()
    }
}

struct AppItem: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let path: String
    let size: Int64
    
    var formattedSize: String {
        return size.formattedStorageSize()
    }
}

struct FileItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    let name: String
    let path: String
    let size: Int64
    let fileExtension: String
    
    var formattedSize: String {
        return size.formattedStorageSize()
    }
    
    var truncatedPath: String { NSString(string: path).abbreviatingWithTildeInPath }
}

struct StorageBreakdown: Codable, Equatable {
    var appsSize: Int64 = 0
    var developerSize: Int64 = 0
    var mediaSize: Int64 = 0
    var documentsSize: Int64 = 0
    var otherSize: Int64 = 0
    var topFiles: [FileItem] = []
}

struct PinnedFolder: Identifiable, Codable, Equatable {
    var id = UUID()
    let name: String
    let path: String
    var size: Int64 = 0
    
    var formattedSize: String {
        return size.formattedStorageSize()
    }
    
    var truncatedPath: String { NSString(string: path).abbreviatingWithTildeInPath }
}

// MARK: - ByteCountFormatter Extension

extension Int64 {
    private static let storageFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB, .useKB, .useBytes]
        formatter.countStyle = .file
        return formatter
    }()
    
    func formattedStorageSize() -> String {
        Self.storageFormatter.string(fromByteCount: self)
    }
}

// MARK: - Storage Manager Engine

class StorageManager {
    
    /// Fetches all mounted volumes (internal & external drives)
    func fetchDrives() -> [DriveInfo] {
        var drives: [DriveInfo] = []
        let keys: [URLResourceKey] = [.volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeIsInternalKey]
        
        // Always attempt root /
        let rootURL = URL(fileURLWithPath: "/")
        if let rootDrive = getDriveInfo(for: rootURL, isInternalDefault: true) {
            drives.append(rootDrive)
        }
        
        // Query mounted volumes
        let volumeURLs = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        for url in volumeURLs {
            if url.path == "/" { continue } // Already added root
            if let drive = getDriveInfo(for: url, isInternalDefault: false) {
                drives.append(drive)
            }
        }
        return drives
    }
    
    private func getDriveInfo(for url: URL, isInternalDefault: Bool) -> DriveInfo? {
        do {
            let values = try url.resourceValues(forKeys: [.volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeIsInternalKey])
            let name = values.volumeLocalizedName ?? url.lastPathComponent
            let total = Int64(values.volumeTotalCapacity ?? 0)
            let free = Int64(values.volumeAvailableCapacity ?? 0)
            let isInternal = values.volumeIsInternal ?? isInternalDefault
            
            // Exclude read-only installers (dmg) and small virtual volumes
            guard total > 100 * 1024 * 1024 else { return nil } // Min 100 MB
            
            return DriveInfo(name: name, path: url.path, totalSpace: total, freeSpace: free, isInternal: isInternal)
        } catch {
            return nil
        }
    }
    
    /// Scans /Applications and ~/Applications for app bundle sizes
    func scanApplications() async -> [AppItem] {
        return await Task.detached(priority: .userInitiated) {
            var items: [AppItem] = []
            let appDirs = ["/Applications", "\(NSHomeDirectory())/Applications"]
            
            for dirPath in appDirs {
                let dirURL = URL(fileURLWithPath: dirPath)
                guard let contents = try? FileManager.default.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: [.isPackageKey], options: [.skipsHiddenFiles]) else {
                    continue
                }
                
                for itemURL in contents {
                    if itemURL.pathExtension == "app" {
                        let appSize = self.getDirectorySize(at: itemURL)
                        let appName = itemURL.deletingPathExtension().lastPathComponent
                        items.append(AppItem(name: appName, path: itemURL.path, size: appSize))
                    }
                }
            }
            
            // Sort by size descending
            items.sort { $0.size > $1.size }
            return items
        }.value
    }
    
    /// Categorizes the files in Downloads, Documents and Desktop, and measures Xcode's developer data
    func scanFilesAndCategories() async -> StorageBreakdown {
        return await Task.detached(priority: .userInitiated) {
            let home = URL(fileURLWithPath: NSHomeDirectory())
            var breakdown = self.categorizeFiles(
                in: ["Downloads", "Documents", "Desktop"].map(home.appendingPathComponent),
                skipping: Self.heavyFolders.union(["Library", "Applications"])
            )
            breakdown.developerSize = self.getDirectorySize(at: home.appendingPathComponent("Library/Developer"))
            return breakdown
        }.value
    }
    
    /// Categorizes the apps and files on another volume (e.g. an external SSD)
    func scanDriveBreakdown(at url: URL) async -> StorageBreakdown {
        return await Task.detached(priority: .userInitiated) {
            self.categorizeFiles(in: [url], skipping: Self.heavyFolders.union(["Library", "System", "Volumes"]), measuringApps: true)
        }.value
    }
    
    /// Public async API to calculate a directory size on a detached utility thread
    func getDirectorySizeAsync(at url: URL) async -> Int64 {
        return await Task.detached(priority: .utility) {
            return self.getDirectorySize(at: url)
        }.value
    }
    
    // MARK: - Scanning
    
    /// Folders skipped everywhere for speed
    private static let heavyFolders: Set<String> = ["node_modules", ".git", "Pods", "Carthage", ".build"]
    private static let fileKeys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
    
    private static let mediaExtensions: Set<String> = [
        "mp4", "mov", "avi", "mkv", "webm", "flv", "m4v",
        "mp3", "wav", "aac", "flac", "m4a", "ogg",
        "png", "jpg", "jpeg", "gif", "heic", "tiff", "webp", "svg",
        "dmg", "iso", "zip", "tar", "gz", "rar", "7z" // Grouping archives under media/other
    ]
    private static let documentExtensions: Set<String> = [
        "pdf", "txt", "pages", "key", "numbers", "doc", "docx",
        "xls", "xlsx", "ppt", "pptx", "md", "rtf", "json", "csv",
        "yaml", "xml", "html", "css", "js", "ts", "swift"
    ]
    
    private func categorizeFiles(in folders: [URL], skipping skipped: Set<String>, measuringApps: Bool = false) -> StorageBreakdown {
        var breakdown = StorageBreakdown()
        for folder in folders {
            visitItems(in: folder, skipping: skipped, options: [.skipsHiddenFiles, .skipsPackageDescendants]) { url, enumerator in
                if measuringApps && url.pathExtension == "app" {
                    breakdown.appsSize += self.getDirectorySize(at: url)
                    enumerator.skipDescendants()
                    return
                }
                guard let size = Self.fileSize(of: url), size > 0 else { return }
                let fileExtension = url.pathExtension.lowercased()
                if Self.mediaExtensions.contains(fileExtension) {
                    breakdown.mediaSize += size
                } else if Self.documentExtensions.contains(fileExtension) {
                    breakdown.documentsSize += size
                } else {
                    breakdown.otherSize += size
                }
                
                // Keep only the five largest files instead of collecting every file on the disk
                if breakdown.topFiles.count < 5 || size > breakdown.topFiles[4].size {
                    let file = FileItem(name: url.lastPathComponent, path: url.path, size: size, fileExtension: fileExtension)
                    let index = breakdown.topFiles.firstIndex { $0.size < size } ?? breakdown.topFiles.count
                    breakdown.topFiles.insert(file, at: index)
                    if breakdown.topFiles.count > 5 { breakdown.topFiles.removeLast() }
                }
            }
        }
        return breakdown
    }
    
    /// Total size of the files in a folder or app bundle
    private func getDirectorySize(at url: URL) -> Int64 {
        var size: Int64 = 0
        visitItems(in: url, skipping: Self.heavyFolders, options: [.skipsHiddenFiles]) { item, _ in
            size += Self.fileSize(of: item) ?? 0
        }
        return size
    }
    
    private func visitItems(
        in folder: URL,
        skipping skipped: Set<String>,
        options: FileManager.DirectoryEnumerationOptions,
        visit: (URL, FileManager.DirectoryEnumerator) -> Void
    ) {
        guard let enumerator = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: Array(Self.fileKeys), options: options
        ) else { return }
        
        // The pool frees each item right away; otherwise memory grows until the whole scan ends
        while autoreleasepool(invoking: {
            guard let url = enumerator.nextObject() as? URL else { return false }
            if skipped.contains(url.lastPathComponent) {
                enumerator.skipDescendants()
            } else {
                visit(url, enumerator)
            }
            return true
        }) {}
    }
    
    /// Size of a regular file, or nil for folders and unreadable items
    private static func fileSize(of url: URL) -> Int64? {
        guard let values = try? url.resourceValues(forKeys: fileKeys), values.isRegularFile == true else { return nil }
        return Int64(values.fileSize ?? 0)
    }
}
