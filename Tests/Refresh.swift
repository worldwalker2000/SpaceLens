import Foundation

@main struct RefreshTest {
    @MainActor static func main() async throws {
        let fm = FileManager.default
        let dir = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(
            ".build/" + UUID().uuidString)
        let nested = dir.appendingPathComponent("One/Two")
        try fm.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let file = nested.appendingPathComponent("example.txt")
        try Data([42]).write(to: file)
        let m = Model()
        m.select(dir.path)
        precondition(!m.busy && m.job == nil && m.stack.isEmpty)
        m.start(dir.path)
        await m.job?.value
        for _ in 0..<2 {
            let child = m.stack.last!.children.first!
            m.open(Large(item: child, path: m.path + "/" + child.name))
        }
        m.search = "example"
        try fm.removeItem(at: file)
        m.removedPath = file.path
        m.start(dir.path)
        precondition(m.busy && m.path == nested.path && m.stack.last!.files == 1)
        await m.job?.value
        precondition(!m.busy && m.path == nested.path && m.search == "example" && m.stack.last!.files == 0)
        m.large = true
        m.start(dir.path)
        await m.job?.value
        precondition(m.large && m.path == nested.path && m.search == "example")
        try fm.removeItem(at: nested)
        m.start(dir.path)
        await m.job?.value
        precondition(m.path == dir.path + "/One" && m.search.isEmpty)
        m.start(dir.path)
        let old = m.job
        m.select(home)
        await old?.value
        precondition(!m.busy && m.stack.isEmpty && m.origin == home)
        print(
            "Passed selection, refresh, folder restoration, filters, largest files, parent fallback and cancellation"
        )
    }
}
