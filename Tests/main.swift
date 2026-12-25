import Foundation

let fm = FileManager.default
let dir = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(
    ".build/test-" + UUID().uuidString)
try fm.createDirectory(at: dir, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: dir) }
let hidden = dir.appendingPathComponent(".hidden")
try fm.createDirectory(at: hidden, withIntermediateDirectories: false)
let file = hidden.appendingPathComponent("🌵.bin")
try Data((0..<65536).map { _ in UInt8.random(in: 0...255) }).write(to: file)
try fm.linkItem(at: file, to: dir.appendingPathComponent("link"))
try fm.createSymbolicLink(at: dir.appendingPathComponent("cycle"), withDestinationURL: dir)
for i in 0..<510 { try Data([1]).write(to: hidden.appendingPathComponent(String(i))) }
let scan = Scan()
let root = try scan.run(dir.path)
precondition(root.children.count == 3 && root.files == 513 && root.skipped == 0)
var fileStat = stat()
precondition(lstat(file.path, &fileStat) == 0)
precondition(scan.largest.count == 250 && scan.largest.first!.item.bytes == fileStat.st_blocks * 512)
precondition(root.children.contains { $0.name == ".hidden" && $0.children.count == 511 })
var expected: Int64 = 0
var seen = Set<ino_t>()
for path in [dir.path] + (try fm.subpathsOfDirectory(atPath: dir.path)).map({ dir.path + "/" + $0 }) {
    var s = stat()
    precondition(lstat(path, &s) == 0)
    if seen.insert(s.st_ino).inserted { expected += s.st_blocks * 512 }
}
precondition(root.bytes == expected)
let repeated = try scan.run(dir.path)
precondition(
    repeated.bytes == expected && scan.largest.filter { $0.item.inode == fileStat.st_ino }.count == 1)
// Treat the fixture as a home folder so a checkout anywhere can run these tests.
let item = Entry(file.lastPathComponent, fileStat)
precondition(trashAllowed(file.path, item: item, home: dir.path))
precondition(!trashAllowed(file.path, item: item, home: dir.path + "/other"))
precondition(!trashAllowed(file.path, item: root, home: dir.path))
item.skipped = 1
precondition(!trashAllowed(file.path, item: item, home: dir.path))
let protected = dir.appendingPathComponent("Library")
try fm.createDirectory(at: protected, withIntermediateDirectories: false)
var protectedStat = stat()
precondition(lstat(protected.path, &protectedStat) == 0)
precondition(!trashAllowed(protected.path, item: Entry("Library", protectedStat), home: dir.path))
let cycle = root.children.first { $0.name == "cycle" }!
precondition(!trashAllowed(dir.path + "/cycle", item: cycle, home: dir.path))
print(
    "Passed: hidden paths, Unicode, recursion, symlinks, hard links, allocated totals, largest files, Trash guards"
)
