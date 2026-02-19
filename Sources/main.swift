import AppKit
import Carbon.HIToolbox
import SwiftUI

// ── Model ──────────────────────────────────────────────────────

struct ClipItem: Identifiable {
    let id: UUID
    let content: Content
    let date: Date
    enum Content { case text(String), image(NSImage) }

    init(content: Content, id: UUID = UUID(), date: Date = Date()) {
        self.id = id; self.content = content; self.date = date
    }

    var ago: String {
        let s = max(0, Int(-date.timeIntervalSinceNow))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86400 { return "\(s / 3600)h" }
        return "\(s / 86400)d"
    }
}

// ── Manager ────────────────────────────────────────────────────

final class ClipboardManager: ObservableObject {
    static let shared = ClipboardManager()
    @Published var items: [ClipItem] = []
    @Published var search = ""
    @Published var sel = 0
    private var changeCount: Int
    private let cap = 50

    private static let dir: URL = {
        let d = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".nano-clipboard")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private static let historyFile = dir.appendingPathComponent("history.json")

    private struct Entry: Codable { let id: String, type: String, text: String?, date: Date }

    var filtered: [ClipItem] {
        guard !search.isEmpty else { return items }
        return items.filter {
            switch $0.content {
            case .text(let s): return s.localizedCaseInsensitiveContains(search)
            case .image: return "image".localizedCaseInsensitiveContains(search)
            }
        }
    }

    var rowsPerCol: Int {
        let n = filtered.count
        return n > 0 ? Int(ceil(Double(n) / 3.0)) : 0
    }

    private init() {
        changeCount = NSPasteboard.general.changeCount
        load()
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func save() {
        let entries = items.map { item -> Entry in
            switch item.content {
            case .text(let s):
                return Entry(id: item.id.uuidString, type: "text", text: s, date: item.date)
            case .image(let img):
                if let tiff = img.tiffRepresentation,
                   let rep = NSBitmapImageRep(data: tiff),
                   let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: Self.dir.appendingPathComponent("\(item.id.uuidString).png"))
                }
                return Entry(id: item.id.uuidString, type: "image", text: nil, date: item.date)
            }
        }
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(entries) { try? data.write(to: Self.historyFile) }

        // Clean orphaned image files
        let validIDs = Set(items.compactMap {
            if case .image = $0.content { return $0.id.uuidString }; return nil
        })
        if let files = try? FileManager.default.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension == "png" {
                if !validIDs.contains(f.deletingPathExtension().lastPathComponent) {
                    try? FileManager.default.removeItem(at: f)
                }
            }
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: Self.historyFile) else { return }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        guard let entries = try? dec.decode([Entry].self, from: data) else { return }
        items = entries.compactMap { e in
            guard let uuid = UUID(uuidString: e.id) else { return nil }
            switch e.type {
            case "text":
                guard let t = e.text else { return nil }
                return ClipItem(content: .text(t), id: uuid, date: e.date)
            case "image":
                let url = Self.dir.appendingPathComponent("\(e.id).png")
                guard let img = NSImage(contentsOf: url), img.isValid else { return nil }
                return ClipItem(content: .image(img), id: uuid, date: e.date)
            default: return nil
            }
        }
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != changeCount else { return }
        changeCount = pb.changeCount
        if let s = pb.string(forType: .string),
           !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items.removeAll { if case .text(let t) = $0.content { return t == s }; return false }
            items.insert(ClipItem(content: .text(s)), at: 0)
        } else if pb.canReadItem(withDataConformingToTypes: [
            NSPasteboard.PasteboardType.tiff.rawValue,
            NSPasteboard.PasteboardType.png.rawValue,
        ]), let img = NSImage(pasteboard: pb), img.isValid {
            items.insert(ClipItem(content: .image(img)), at: 0)
        } else { return }
        if items.count > cap { items = Array(items.prefix(cap)) }
        save()
    }

    func paste(_ item: ClipItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.content {
        case .text(let s): pb.setString(s, forType: .string)
        case .image(let img): pb.writeObjects([img])
        }
        changeCount = pb.changeCount
        if let i = items.firstIndex(where: { $0.id == item.id }) {
            items.insert(items.remove(at: i), at: 0)
        }
        save()
    }

    enum Dir { case up, down, left, right }
    func move(_ d: Dir) {
        let n = filtered.count
        guard n > 0 else { return }
        let rpc = rowsPerCol
        guard rpc > 0 else { return }
        let row = sel % rpc
        let col = sel / rpc
        switch d {
        case .up:    if row > 0 { sel -= 1 }
        case .down:  if row + 1 < rpc && sel + 1 < n { sel += 1 }
        case .left:  if col > 0 { sel -= rpc }
        case .right: let next = sel + rpc; if next < n { sel = next }
        }
    }

    func pasteSelected() -> Bool {
        let f = filtered
        guard sel < f.count else { return false }
        paste(f[sel]); return true
    }

    func deleteSelected() {
        let f = filtered
        guard sel < f.count else { return }
        items.removeAll { $0.id == f[sel].id }
        sel = min(sel, max(filtered.count - 1, 0))
        save()
    }

    func reset() { search = ""; sel = 0 }
    func clear() { items.removeAll(); sel = 0; save() }
}

// ── SwiftUI ────────────────────────────────────────────────────

struct PanelView: View {
    @ObservedObject var m: ClipboardManager = .shared
    @FocusState private var focused: Bool
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.system(size: 12))
                TextField("Search…", text: $m.search)
                    .textFieldStyle(.plain).font(.system(size: 13)).focused($focused)
                if !m.search.isEmpty {
                    Button { m.search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).font(.system(size: 11))
                    }.buttonStyle(.plain)
                }
                Spacer()
                Text("\(m.items.count) items").font(.system(size: 11)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)

            Divider()

            // 3-column list
            columnList

            Divider()

            // Footer
            HStack(spacing: 0) {
                Button("Clear All") { m.clear() }.buttonStyle(.plain)
                Spacer()
                Hint("←→", "col"); Hint("↑↓", "row"); Hint("↩", "paste")
                Hint("⌫", "del"); Hint("⎋", "close")
            }
            .font(.system(size: 10)).foregroundStyle(.tertiary)
            .padding(.horizontal, 12).padding(.vertical, 5)
        }
        .background(.ultraThinMaterial)
        .onAppear { focused = true }
    }

    @ViewBuilder private var columnList: some View {
        let f = m.filtered
        if f.isEmpty {
            Text(m.search.isEmpty ? "No history" : "No matches")
                .foregroundStyle(.secondary).font(.system(size: 12))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let rpc = m.rowsPerCol
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        colSlice(f, from: 0, rpc: rpc)
                        Divider()
                        colSlice(f, from: rpc, rpc: rpc)
                        Divider()
                        colSlice(f, from: 2 * rpc, rpc: rpc)
                    }
                }
                .onChange(of: m.sel) { _, v in
                    guard v < f.count else { return }
                    withAnimation(.linear(duration: 0.05)) { proxy.scrollTo(f[v].id, anchor: .center) }
                }
            }
        }
    }

    private func colSlice(_ f: [ClipItem], from start: Int, rpc: Int) -> some View {
        VStack(spacing: 0) {
            let end = min(start + rpc, f.count)
            if start < f.count {
                ForEach(start..<end, id: \.self) { i in
                    ListRow(item: f[i], selected: i == m.sel)
                        .id(f[i].id)
                        .contentShape(Rectangle())
                        .onTapGesture { m.paste(f[i]); onDismiss() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }
}

struct ListRow: View {
    let item: ClipItem
    let selected: Bool

    var body: some View {
        HStack(spacing: 6) {
            rowContent
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(item.ago)
                .font(.system(size: 10)).foregroundStyle(.tertiary).fixedSize()
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(selected ? Color.accentColor.opacity(0.2) : .clear)
    }

    @ViewBuilder private var rowContent: some View {
        switch item.content {
        case .text(let s):
            Text(s.replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 11)).lineLimit(1)
        case .image(let img):
            HStack(spacing: 4) {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 24, height: 16).clipped().cornerRadius(2)
                Text("\(Int(img.size.width))×\(Int(img.size.height))")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }
}

struct Hint: View {
    let k: String, l: String
    init(_ k: String, _ l: String) { self.k = k; self.l = l }
    var body: some View {
        (Text(k).fontWeight(.medium) + Text(" " + l))
            .font(.system(size: 10)).foregroundStyle(.tertiary).padding(.leading, 8)
    }
}

// ── Panel ──────────────────────────────────────────────────────

final class Panel: NSPanel {
    let onDismiss: () -> Void

    init(dismiss: @escaping () -> Void) {
        onDismiss = dismiss
        super.init(
            contentRect: .init(x: 0, y: 0, width: 800, height: 360),
            styleMask: [.nonactivatingPanel],
            backing: .buffered, defer: false
        )
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
    }

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let m = ClipboardManager.shared
            switch event.keyCode {
            case 123: if m.search.isEmpty { m.move(.left); return }    // ←
            case 124: if m.search.isEmpty { m.move(.right); return }   // →
            case 125: m.move(.down); return                             // ↓
            case 126: m.move(.up); return                               // ↑
            case 36: if m.pasteSelected() { onDismiss() }; return       // ↩
            case 53:                                                     // ⎋
                if !m.search.isEmpty { m.search = "" } else { onDismiss() }
                return
            case 51: if m.search.isEmpty { m.deleteSelected(); return } // ⌫
            case 12 where event.modifierFlags.contains(.command):        // ⌘Q
                NSApp.terminate(nil); return
            default: break
            }
        }
        super.sendEvent(event)
    }
}

// ── App ────────────────────────────────────────────────────────

private weak var _del: AppDelegate?

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: Panel!
    private var hotKeyRef: EventHotKeyRef?
    private var prevApp: NSRunningApplication?
    private var animating = false

    func applicationDidFinishLaunching(_: Notification) {
        NSApp.setActivationPolicy(.accessory)
        _del = self

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil)
            b.image?.isTemplate = true
            b.action = #selector(toggle)
            b.target = self
        }

        panel = Panel { [weak self] in self?.hide() }
        panel.contentView = NSHostingView(rootView: PanelView(onDismiss: { [weak self] in self?.hide() }))

        let hkID = EventHotKeyID(signature: 0x4E434C50, id: 1)
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ -> OSStatus in
            _del?.toggle(); return noErr
        }, 1, &spec, nil, nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(cmdKey | shiftKey),
                            hkID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    @objc func toggle() {
        guard !animating else { return }
        panel.isVisible ? hide() : show()
    }

    private func show() {
        prevApp = NSWorkspace.shared.frontmostApplication
        ClipboardManager.shared.reset()

        guard let screen = NSScreen.main else { return }
        let sf = screen.visibleFrame
        let pw = sf.width
        let ph: CGFloat = 360
        let x = sf.origin.x
        let yFinal = sf.origin.y

        panel.setFrame(NSRect(x: x, y: yFinal - ph, width: pw, height: ph), display: false)
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        animating = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.panel.animator().setFrame(
                NSRect(x: x, y: yFinal, width: pw, height: ph), display: true)
        }) { [weak self] in self?.animating = false }
    }

    private func hide() {
        let frame = panel.frame
        let yEnd = (NSScreen.main?.visibleFrame.origin.y ?? 0) - frame.height

        animating = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            self.panel.animator().setFrame(
                NSRect(x: frame.origin.x, y: yEnd, width: frame.width, height: frame.height), display: true)
        }) { [weak self] in
            self?.panel.orderOut(nil)
            self?.prevApp?.activate()
            self?.animating = false
        }
    }
}

// ── Main ───────────────────────────────────────────────────────

// Auto-background: `nano-clipboard` returns immediately,
// `nano-clipboard --foreground` stays attached (for LaunchAgent / debugging)
if !CommandLine.arguments.contains("--foreground") {
    let task = Process()
    var pathBuf = [CChar](repeating: 0, count: 1024)
    var pathSize: UInt32 = 1024
    _NSGetExecutablePath(&pathBuf, &pathSize)
    task.executableURL = URL(fileURLWithPath: String(cString: pathBuf))
    task.arguments = ["--foreground"]
    task.standardInput = FileHandle.nullDevice
    task.standardOutput = FileHandle.nullDevice
    task.standardError = FileHandle.nullDevice
    do {
        try task.run()
        print("nano-clipboard running (pid \(task.processIdentifier))")
    } catch {
        fputs("failed to start: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
    exit(0)
}

let app = NSApplication.shared
let d = AppDelegate()
app.delegate = d
app.run()
