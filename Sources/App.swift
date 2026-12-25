import SwiftUI

func size(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
let colors: [Color] = [.blue, .teal, .indigo, .orange, .pink, .purple, .green, .cyan]
struct Place: Identifiable {
    let title: String, icon: String, id: String
    init(_ title: String, _ icon: String, _ path: String) {
        self.title = title
        self.icon = icon
        id = path
    }
}
let locations = [
    (
        "Locations",
        [
            Place("Mac Data", "internaldrive", dataPath), Place("Home", "house", home),
            Place("Downloads", "arrow.down.circle", home + "/Downloads"),
            Place("Documents", "doc", home + "/Documents"),
        ]
    ),
    (
        "Apps & data",
        [
            Place("Applications", "square.grid.2x2", "/Applications"),
            Place("App Support", "shippingbox", home + "/Library/Application Support"),
            Place("Containers", "square.stack.3d.up", home + "/Library/Containers"),
            Place("Group Containers", "person.2", home + "/Library/Group Containers"),
            Place("Developer", "hammer", home + "/Library/Developer"),
            Place("Caches", "archivebox", home + "/Library/Caches"),
        ]
    ),
    (
        "System data",
        [
            Place("User Library", "books.vertical", home + "/Library"),
            Place("Shared Library", "building.2", "/Library"),
            Place("Private / var", "gearshape", "/private/var"), Place("System Volume", "lock", "/"),
        ]
    ),
]
func titleFor(_ path: String) -> String {
    locations.flatMap { $0.1 }.first { $0.id == path }?.title ?? URL(fileURLWithPath: path).lastPathComponent
}

@MainActor final class Model: ObservableObject {
    @Published var origin = ""
    @Published var stack = [Entry]()
    @Published var busy = false
    @Published var status = ""
    @Published var current = ""
    @Published var large = false
    @Published var search = ""
    @Published var picked: Large?
    @Published var error: String?
    var scan = Scan()
    private var active: Scan?
    @Published var removedPath: String?
    var job: Task<Void, Never>?
    var path: String { stack.dropFirst().reduce(origin) { ($0 == "/" ? "" : $0) + "/" + $1.name } }
    func select(_ path: String) {
        active = nil
        removedPath = nil
        job?.cancel()
        job = nil
        busy = false
        origin = path
        stack = []
        scan = Scan()
        clear()
    }
    func clear() {
        picked = nil
        search = ""
        large = false
    }
    func start(_ path: String) {
        if path != origin { select(path) }
        guard !busy else { return }
        busy = true
        status = "Starting scan…"
        current = path
        let worker = Scan()
        active = worker
        worker.progress = { [weak self, weak worker] count, file in
            DispatchQueue.main.async {
                guard let self, let worker, self.active === worker else { return }
                self.status = "\(count.formatted()) items checked"
                self.current = file
            }
        }
        job = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let root = try worker.run(path)
                try Task.checkCancellation()
                await self?.finish(worker, root)
            } catch {
                if !Task.isCancelled { await self?.finish(worker, nil) }
            }
        }
    }
    func finish(_ worker: Scan, _ root: Entry?) {
        guard active === worker else { return }
        active = nil
        job = nil
        busy = false
        guard let root else {
            select(origin)
            error = "Couldn’t scan " + origin + ". Check that the folder exists and is readable."
            return
        }
        // Follow the path currently on screen, even if the user navigated during the scan.
        var restored = [root]
        for old in stack.dropFirst() {
            guard let next = restored.last?.children.first(where: { $0.folder && $0.name == old.name }) else {
                break
            }
            restored.append(next)
        }
        if restored.count < stack.count { clear() }
        picked = nil
        scan = worker
        removedPath = nil
        stack = restored
    }
    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Scan"
        if panel.runModal() == .OK, let url = panel.url { start(url.resolvingSymlinksInPath().path) }
    }
    func open(_ row: Large) {
        guard row.path != removedPath else { return }
        if row.item.folder && !large {
            clear()
            stack.append(row.item)
        } else {
            reveal(row.path)
        }
    }
    func reveal(_ file: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: displayPath(file))])
    }
    func trash(_ row: Large) {
        guard !busy else { return }
        let file = displayPath(row.path)
        guard trashAllowed(file, item: row.item) else {
            error = "The item changed or is protected. Please rescan."
            return
        }
        do {
            try FileManager.default.trashItem(at: URL(fileURLWithPath: file), resultingItemURL: nil)
            picked = nil
            removedPath = row.path
            start(origin)
        } catch { self.error = error.localizedDescription }
    }
}

#if !MODEL_TEST
    @main
#endif
struct SpaceLens: App {
    var body: some Scene {
        Window("Space Lens", id: "main") { Content().frame(minWidth: 900, minHeight: 620) }
            .defaultSize(width: 1100, height: 740)
    }
}

struct Disk: View {
    var body: some View {
        if let stats = try? FileManager.default.attributesOfFileSystem(forPath: dataPath),
            let total = stats[.systemSize] as? Int64, let free = stats[.systemFreeSize] as? Int64
        {
            VStack(alignment: .leading, spacing: 7) {
                Label("Startup disk", systemImage: "internaldrive").font(.headline)
                ProgressView(value: Double(total - free), total: Double(total)).tint(.teal)
                Text("\(size(free)) free of \(size(total))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct Content: View {
    @StateObject var m = Model()
    @State var info = false
    @State var pending: Large?
    var body: some View {
        NavigationSplitView {
            List(
                selection: Binding<String?>(
                    get: { m.origin }, set: { if let p = $0, p != m.origin { m.select(p) } })
            ) {
                Label("Overview", systemImage: "chart.pie").tag("")
                ForEach(locations.indices, id: \.self) { i in
                    Section(locations[i].0) {
                        ForEach(locations[i].1) { place in
                            Label(place.title, systemImage: place.icon).tag(place.id)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { Disk().id(m.busy).padding() }
            .navigationSplitViewColumnWidth(min: 200, ideal: 218, max: 280)
        } detail: {
            Group {
                if let node = m.stack.last {
                    browser(node).id(m.path)
                } else {
                    GeometryReader { area in
                        ScrollView {
                            Group {
                                if m.busy {
                                    scanProgress
                                } else if m.origin.isEmpty {
                                    welcome
                                } else {
                                    locationPreview
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: area.size.height)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                }
            }
            .navigationTitle(m.origin.isEmpty ? "Space Lens" : titleFor(m.origin))
            .toolbar {
                Button("Scan Folder…", systemImage: "folder.badge.plus", action: m.choose).keyboardShortcut(
                    "o")
                Button("Rescan", systemImage: "arrow.clockwise") { m.start(m.origin) }.disabled(
                    m.stack.isEmpty || m.busy
                ).keyboardShortcut("r")
                Button("Scan details", systemImage: "info.circle") { info = true }
            }
        }
        .sheet(isPresented: $info) { details }
        .alert("Space Lens", isPresented: Binding(get: { m.error != nil }, set: { if !$0 { m.error = nil } }))
        {
            Button("OK") {}
        } message: {
            Text(m.error ?? "")
        }
        .alert(
            "Move to Trash?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            presenting: pending
        ) { row in
            Button("Move to Trash", role: .destructive) { m.trash(row) }
            Button("Cancel", role: .cancel) {}
        } message: { row in
            Text(
                "\(displayPath(row.path))\n\n\(size(row.item.bytes)) on disk. Folders include all contents. This may remove app or synced data. Emptying Trash may free space."
            )
        }
    }

    var locationPreview: some View {
        let place = locations.flatMap { $0.1 }.first { $0.id == m.origin }
        return VStack(spacing: 16) {
            Image(systemName: place?.icon ?? "folder")
                .font(.system(size: 50)).foregroundStyle(.tint)
            Text(titleFor(m.origin)).font(.largeTitle.bold())
            Text(m.origin).foregroundStyle(.secondary).textSelection(.enabled)
            Button("Start Scanning") { m.start(m.origin) }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .keyboardShortcut(.defaultAction).padding(.top, 8)
        }.padding(40)
    }

    var scanProgress: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Scanning " + titleFor(m.origin)).font(.title2.bold())
            Text(m.status).monospacedDigit()
            Text(m.current).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).frame(
                maxWidth: 500)
            Button("Cancel") { m.select(m.origin) }.keyboardShortcut(.cancelAction)
        }
    }

    var welcome: some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(systemName: "chart.pie.fill").font(.system(size: 55)).foregroundStyle(.teal, .blue)
            Text("Explore your storage").font(.largeTitle.bold())
            Text(
                "Start with the writable data volume or choose a folder. Follow the biggest directories down to individual files."
            ).font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Scan Mac Data") { m.start(dataPath) }.buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                Button("Choose Folder…", action: m.choose)
            }.controlSize(.large)
            VStack(alignment: .leading, spacing: 10) {
                Label("Full Disk Access", systemImage: "lock.shield")
                    .font(.headline).labelStyle(.titleAndIcon)
                Text(
                    "You can scan without it, but macOS may hide protected data such as Mail and Messages from your totals."
                )
                .foregroundStyle(.secondary)
                Text("In Settings, turn on Space Lens or use + to add it. Then quit and reopen the app.")
                diskAccessButton.controlSize(.large).padding(.top, 3)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
            Button("What’s included in a scan?") { info = true }.buttonStyle(.link)
        }.frame(maxWidth: 490).padding(40)
    }

    var diskAccessButton: some View {
        Button("Open Full Disk Access Settings…", systemImage: "arrow.up.forward.app") {
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
            if !NSWorkspace.shared.open(url) {
                info = false
                m.error = "Open System Settings → Privacy & Security → Full Disk Access."
            }
        }.labelStyle(.titleAndIcon)
    }

    var details: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("How storage is counted").font(.title.bold())
            Text(
                "Mac Data covers the writable startup volume. System Volume covers the root filesystem. Scans stay on one device and skip symbolic link targets. Hard links count once. Folder totals include directory metadata."
            )
            Text(
                "For app data outside Applications, check App Support, Containers and Caches. These locations overlap with Mac Data."
            )
            Text(
                "Sizes use allocated blocks. APFS clones can share blocks, and snapshots, other volumes, unreadable files and purgeable storage can affect disk totals. These paths don’t reproduce Apple’s categories or predict space freed."
            )
            Text(
                "For broader access, add Space Lens in System Settings → Privacy & Security → Full Disk Access, then quit and reopen. Some locations may still be restricted."
            )
            if !m.busy, let root = m.stack.first {
                Text("Skipped: \(root.skipped) • showing up to 500").font(.headline)
                if root.skipped > 0 {
                    ScrollView {
                        Text(m.scan.issues.joined(separator: "\n")).textSelection(.enabled).frame(
                            maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 150)
                }
            }
            HStack {
                diskAccessButton
                Spacer()
                Button("Done") { info = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 530)
    }

    func browser(_ node: Entry) -> some View {
        let base = m.path
        let rows =
            m.large
            ? m.scan.largest
            : node.children.map { Large(item: $0, path: (base == "/" ? "" : base) + "/" + $0.name) }
        let filtered = rows.filter { row in
            row.path != m.removedPath
                && (m.search.isEmpty || row.item.name.localizedCaseInsensitiveContains(m.search))
        }
        let scale = max(1, rows.first?.item.bytes ?? 0)
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button {
                        m.clear()
                        m.stack.removeLast()
                    } label: {
                        Image(systemName: "chevron.left")
                    }.disabled(m.stack.count < 2 || m.large).keyboardShortcut("[")
                    Menu {
                        ForEach(Array(m.stack.enumerated().reversed()), id: \.offset) { i, ancestor in
                            Button(i == 0 ? titleFor(m.origin) : ancestor.name) {
                                m.clear()
                                m.stack = Array(m.stack.prefix(i + 1))
                            }
                        }
                    } label: {
                        Text(base).lineLimit(1).truncationMode(.middle)
                    }.fixedSize(horizontal: false, vertical: true).disabled(m.large)
                    Button("Reveal", systemImage: "finder") { m.reveal(base) }.labelStyle(.iconOnly)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(m.large ? "Largest files" : (m.stack.count == 1 ? titleFor(base) : node.name)).font(
                        .title.bold()
                    ).lineLimit(1)
                    Spacer()
                    Text(size(m.large ? (m.stack.first?.bytes ?? 0) : node.bytes)).font(.title.bold())
                        .monospacedDigit()
                }
                if !m.large && node.bytes > 0 {
                    GeometryReader { g in
                        HStack(spacing: 0) {
                            ForEach(Array(node.children.prefix(8).enumerated()), id: \.offset) { i, child in
                                colors[i].frame(
                                    width: g.size.width * Double(child.bytes) / Double(node.bytes)
                                )
                                .help(child.name + " • " + size(child.bytes))
                                .onTapGesture {
                                    m.open(
                                        Large(item: child, path: (base == "/" ? "" : base) + "/" + child.name)
                                    )
                                }
                            }
                            Color.secondary.opacity(0.25).help("Other items and folder metadata")
                        }.clipShape(RoundedRectangle(cornerRadius: 5))
                    }.frame(height: 17)
                }
                HStack {
                    Text(
                        m.large
                            ? "Top \(rows.count) files across the entire scan • total above includes all items"
                            : "\(node.children.count.formatted()) items • \(node.files.formatted()) files including subfolders"
                    )
                    .foregroundStyle(.secondary)
                    Spacer()
                    if let root = m.stack.first, root.skipped > 0 {
                        Button("\(root.skipped) skipped in scan") { info = true }.buttonStyle(.link).tint(
                            .orange)
                    }
                }.font(.callout)
                HStack {
                    Picker("", selection: $m.large) {
                        Text("Folders & files").tag(false)
                        Text("Largest files").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 250)
                        .onChange(of: m.large) {
                            m.picked = nil
                            m.search = ""
                        }
                    Spacer()
                    TextField("Filter by name", text: $m.search).textFieldStyle(.roundedBorder).frame(
                        maxWidth: 215
                    ).onChange(of: m.search) { m.picked = nil }
                }
            }.padding(20)
            Divider()
            List(
                selection: Binding<String?>(
                    get: { m.picked?.id }, set: { id in m.picked = filtered.first { $0.id == id } })
            ) {
                ForEach(filtered) { row in
                    let index = rows.prefix(8).firstIndex { $0.id == row.id }
                    line(row, tint: index.map { colors[$0] } ?? .secondary, scale: scale)
                        .tag(row.id)
                }
            }.listStyle(.inset).alternatingRowBackgrounds()
                .contextMenu(forSelectionType: String.self) { ids in
                    if let row = filtered.first(where: { ids.contains($0.id) }) {
                        if row.item.folder { Button("Open Folder") { m.open(row) } }
                        Button("Show in Finder") { m.reveal(row.path) }
                        Button("Move to Trash…", role: .destructive) { pending = row }
                            .disabled(m.busy || !trashAllowed(displayPath(row.path), item: row.item))
                    }
                } primaryAction: { ids in
                    if let row = filtered.first(where: { ids.contains($0.id) }) { m.open(row) }
                }
                .onKeyPress(.return) {
                    if let row = m.picked { m.open(row) }
                    return .handled
                }
                .overlay {
                    if filtered.isEmpty {
                        Text(node.note ?? (m.search.isEmpty ? "No visible items" : "No matches"))
                            .foregroundStyle(.secondary)
                    }
                }
            Divider()
            HStack {
                if m.busy {
                    ProgressView().controlSize(.small)
                    Text(m.removedPath == nil ? "Refreshing sizes…" : "Moved to Trash. Refreshing sizes…")
                    Spacer()
                    Text(m.status).foregroundStyle(.secondary).monospacedDigit()
                } else if let row = m.picked {
                    let file = displayPath(row.path)
                    let allowed = trashAllowed(file, item: row.item)
                    VStack(alignment: .leading) {
                        Text(file).lineLimit(1).truncationMode(.middle).help(file).textSelection(.enabled)
                        if !allowed {
                            Text(
                                row.item.skipped > 0
                                    ? "Incomplete scan • inspect in Finder"
                                    : "Read-only here • inspect in Finder"
                            ).foregroundStyle(.secondary)
                        }
                    }.font(.caption)
                    Spacer()
                    Button("Show in Finder") { m.reveal(file) }
                    Button("Trash…", systemImage: "trash") { pending = row }.disabled(!allowed)
                } else {
                    Text("Double-click to explore a folder or reveal a file in Finder.").foregroundStyle(
                        .secondary)
                    Spacer()
                }
            }.padding(.horizontal, 18).frame(height: 55)
        }
    }
    func line(_ row: Large, tint: Color, scale: Int64) -> some View {
        let item = row.item
        return HStack(spacing: 12) {
            Image(systemName: item.folder ? "folder.fill" : "doc.fill").font(.title2).foregroundStyle(tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                if m.large {
                    Text(row.path).lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(
                        .secondary)
                } else if let note = item.note {
                    Text(note).font(.caption).foregroundStyle(.secondary)
                } else if item.skipped > 0 {
                    Text("\(item.skipped) skipped").font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer()
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.12))
                    Capsule().fill(tint).frame(width: g.size.width * Double(item.bytes) / Double(scale))
                }
            }.frame(width: 110, height: 7)
            Text(size(item.bytes)).monospacedDigit().frame(width: 100, alignment: .trailing)
            Button {
                m.open(row)
            } label: {
                Image(systemName: item.folder ? "chevron.right" : "arrow.up.forward").frame(
                    width: 20, height: 24)
            }.buttonStyle(.borderless)
        }.frame(height: 40).contentShape(Rectangle())
    }
}
