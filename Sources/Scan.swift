import Foundation

let dataPath = "/System/Volumes/Data"
let home = NSHomeDirectory()
func displayPath(_ path: String) -> String {
    for prefix in ["/Users/", "/Applications/", "/Library/", "/private/"] {
        if (path + "/").hasPrefix(dataPath + prefix) {
            let short = String(path.dropFirst(dataPath.count))
            var a = stat()
            var b = stat()
            if lstat(path, &a) == 0, lstat(short, &b) == 0, a.st_dev == b.st_dev, a.st_ino == b.st_ino {
                return short
            }
        }
    }
    return path
}

final class Entry: Identifiable {
    let name: String
    let device: dev_t
    let inode: ino_t
    let folder: Bool
    var bytes: Int64
    var files = 0
    var skipped = 0
    var children = [Entry]()
    var note: String?
    init(_ name: String, _ s: stat) {
        self.name = name
        device = s.st_dev
        inode = s.st_ino
        folder = s.st_mode & S_IFMT == S_IFDIR
        bytes = s.st_blocks * 512
    }
}

struct Large: Identifiable {
    let item: Entry
    let path: String
    var id: String { path }
}

final class Scan {
    private var links = Set<ino_t>()
    private var device: dev_t = 0
    private var threshold: Int64 = 1
    private(set) var largest = [Large]()
    private(set) var issues = [String]()
    private var count = 0
    private var last = Date.distantPast
    var progress: (Int, String) -> Void = { _, _ in }

    func run(_ path: String) throws -> Entry {
        links.removeAll()
        largest.removeAll()
        issues.removeAll()
        count = 0
        last = .distantPast
        threshold = 1
        defer { links.removeAll() }
        var s = stat()
        guard lstat(path, &s) == 0, s.st_mode & S_IFMT == S_IFDIR else { throw CocoaError(.fileReadUnknown) }
        device = s.st_dev
        let root = Entry(URL(fileURLWithPath: path).lastPathComponent, s)
        try walk(root, path, relativeTo: AT_FDCWD, name: path)
        trim()
        return root
    }

    private func trim() {
        largest.sort { $0.item.bytes > $1.item.bytes }
        if largest.count >= 250 {
            largest.removeLast(largest.count - 250)
            threshold = largest.last!.item.bytes
        }
    }

    private func skip(_ item: Entry, _ path: String, _ reason: String) {
        item.skipped += 1
        item.note = reason
        if issues.count < 500 { issues.append("\(path) — \(reason)") }
    }

    private func walk(_ parent: Entry, _ path: String, relativeTo base: Int32, name: String) throws {
        try Task.checkCancellation()
        // Keep traversal anchored to the open parent if a directory is renamed or replaced.
        let fd = openat(base, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else {
            skip(parent, path, String(cString: strerror(errno)))
            return
        }
        var actual = stat()
        guard fstat(fd, &actual) == 0, actual.st_dev == parent.device, actual.st_ino == parent.inode else {
            close(fd)
            skip(parent, path, "Directory changed during scan")
            return
        }
        guard let dir = fdopendir(fd) else {
            defer { close(fd) }
            skip(parent, path, String(cString: strerror(errno)))
            return
        }
        defer { closedir(dir) }
        while true {
            errno = 0
            guard let p = readdir(dir) else {
                if errno != 0 { skip(parent, path, String(cString: strerror(errno))) }
                break
            }
            let name = withUnsafeBytes(of: &p.pointee.d_name) {
                String(validatingUTF8: $0.baseAddress!.assumingMemoryBound(to: CChar.self))
            }
            guard let name else {
                skip(parent, path, "Invalid filename")
                continue
            }
            if name == "." || name == ".." { continue }
            let full = path == "/" ? "/" + name : path + "/" + name
            count += 1
            if count % 256 == 1 {
                try Task.checkCancellation()
                if Date().timeIntervalSince(last) > 0.15 {
                    progress(count, full)
                    last = Date()
                }
            }
            var s = stat()
            guard fstatat(dirfd(dir), name, &s, AT_SYMLINK_NOFOLLOW) == 0 else {
                let error = String(cString: strerror(errno))
                let child = Entry(name, stat())
                skip(child, full, error)
                parent.children.append(child)
                parent.skipped += 1
                continue
            }
            let child = Entry(name, s)
            if s.st_dev != device {
                child.bytes = 0
                skip(child, full, "Separate volume")
            } else if child.folder {
                try walk(child, full, relativeTo: fd, name: name)
            } else {
                child.files = 1
                if s.st_nlink > 1 && !links.insert(s.st_ino).inserted {
                    child.bytes = 0
                    child.note = "Hard link counted elsewhere"
                } else if s.st_mode & S_IFMT == S_IFLNK {
                    child.note = "Symbolic link • target excluded"
                } else if child.bytes >= threshold && s.st_mode & S_IFMT == S_IFREG {
                    largest.append(Large(item: child, path: full))
                    if largest.count >= 500 { trim() }
                }
            }
            parent.children.append(child)
            parent.bytes += child.bytes
            parent.files += child.files
            parent.skipped += child.skipped
        }
        parent.children.sort { $0.bytes > $1.bytes }
    }
}

func trashAllowed(_ path: String, item: Entry, home: String = NSHomeDirectory()) -> Bool {
    let app = Bundle.main.bundlePath
    guard item.skipped == 0, path != app, !app.hasPrefix(path + "/"),
        !(app.hasSuffix(".app") && path.hasPrefix(app + "/"))
    else { return false }
    let parts = path.dropFirst(home.count + 1).split(separator: "/")
    guard path.hasPrefix(home + "/"), !parts.isEmpty, !parts.contains(".."),
        ![".Trash", ".ssh", ".gnupg", ".config", ".aws"].contains(parts[0]),
        !(parts.count == 1
            && [
                "Library", "Desktop", "Documents", "Downloads", "Pictures", "Music", "Movies", "Public",
                "Applications",
            ].contains(parts[0])),
        parts[0] != "Library"
            || (parts.count >= 3
                && ["Caches", "Logs", "Developer", "Application Support", "Containers", "Group Containers"]
                    .contains(parts[1]))
    else { return false }
    var s = stat()
    guard item.inode != 0, lstat(path, &s) == 0,
        s.st_dev == item.device, s.st_ino == item.inode,
        s.st_mode & S_IFMT != S_IFLNK,
        let real = realpath(path, nil)
    else { return false }
    defer { free(real) }
    return String(cString: real) == path
}
