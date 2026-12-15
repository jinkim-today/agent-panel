// Floating always-on-top panel listing every Claude Code session.
// Reads the files written by ~/.claude/hooks/agent-status.py (same data as the SwiftBar plugin).
// Build: swiftc -O AgentPanel.swift -o AgentPanel
// Shortcuts: ⌘⌥A shows/hides the panel, ⌘⌥1…9 jumps to that numbered agent.
import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

let statusDir = (NSHomeDirectory() as NSString).appendingPathComponent(".claude/agent-status")
let staleAfter: TimeInterval = 12 * 3600 // sessions killed without SessionEnd

struct Session: Identifiable {
    let id: String
    let name: String
    let state: String
    let since: Double
    let host: String
    let lastPrompt: String
    let orcaTerminal: String
    let herdrWorkspace: String
    let herdrTab: String
    let herdrSocket: String
}

let icons = ["waiting": "🔴", "error": "⚠️", "working": "⏳", "done": "✅", "idle": "⚪️"]

func loadSessions() -> [Session] {
    let fm = FileManager.default
    let now = Date().timeIntervalSince1970
    guard let files = try? fm.contentsOfDirectory(atPath: statusDir) else { return [] }
    var out: [Session] = []
    for f in files where f.hasSuffix(".json") {
        let path = (statusDir as NSString).appendingPathComponent(f)
        guard let data = fm.contents(atPath: path),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
        let updated = d["updated"] as? Double ?? 0
        if now - updated > staleAfter { continue }
        var name = d["name"] as? String ?? ""
        if name.isEmpty {
            let folder = ((d["cwd"] as? String ?? "") as NSString).lastPathComponent
            let first = d["first_prompt"] as? String ?? ""
            name = first.isEmpty ? "\(folder) (no name)" : "\(folder) · \(first.prefix(25))"
        }
        out.append(Session(
            id: d["session_id"] as? String ?? f,
            name: name,
            state: d["state"] as? String ?? "idle",
            since: d["since"] as? Double ?? now,
            host: d["host"] as? String ?? "",
            lastPrompt: (d["last_prompt"] as? String ?? "").hasPrefix("<") ? "" : d["last_prompt"] as? String ?? "",
            orcaTerminal: d["orca_terminal"] as? String ?? "",
            herdrWorkspace: d["herdr_workspace"] as? String ?? "",
            herdrTab: d["herdr_tab"] as? String ?? "",
            herdrSocket: d["herdr_socket"] as? String ?? ""))
    }
    // Order Jin dragged into place first, then the rest by name, so ⌘⌥1…9 numbers stay put.
    let saved = savedOrder()
    return out.sorted {
        let a = saved.firstIndex(of: orderKey($0)) ?? Int.max, b = saved.firstIndex(of: orderKey($1)) ?? Int.max
        if a != b { return a < b }
        let x = $0.name.lowercased(), y = $1.name.lowercased()
        return x != y ? x < y : $0.id < $1.id
    }
}

// Keyed by name, not session id: /clear starts a new session id but the agent keeps its /rename name.
func orderKey(_ s: Session) -> String { s.name }
func savedOrder() -> [String] { UserDefaults.standard.stringArray(forKey: "order") ?? [] }
func saveOrder(_ sessions: [Session]) {
    let keys = sessions.map(orderKey)
    // Keep keys of agents that are closed right now so they return to their old spot.
    let rest = savedOrder().filter { !keys.contains($0) }
    UserDefaults.standard.set(keys + rest, forKey: "order")
}

// Clicking a done/error row marks it seen, same as the SwiftBar plugin.
func markSeen(_ id: String) {
    let path = (statusDir as NSString).appendingPathComponent("\(id).json")
    guard let data = FileManager.default.contents(atPath: path),
          var d = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
    d["state"] = "idle"
    d["since"] = Date().timeIntervalSince1970
    if let out = try? JSONSerialization.data(withJSONObject: d) {
        try? out.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}

func run(_ path: String, _ args: [String], env: [String: String] = [:]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.environment = ProcessInfo.processInfo.environment.merging(env) { _, new in new }
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { log("run failed \(path): \(error)"); return }
    p.waitUntilExit()
    log("ran \((path as NSString).lastPathComponent) \(args.joined(separator: " ")) -> \(p.terminationStatus)")
}

// Bring Orca forward, show the session's terminal tab, then the Herdr workspace/tab inside it.
func jump(_ s: Session) {
    if s.state == "done" || s.state == "error" { markSeen(s.id) }
    DispatchQueue.global().async {
        if !s.orcaTerminal.isEmpty {
            run("/usr/bin/open", ["-a", "Orca"])
            run("/opt/homebrew/bin/orca", ["terminal", "switch", "--terminal", s.orcaTerminal])
        }
        let herdr = NSHomeDirectory() + "/.local/bin/herdr"
        // Without the socket, herdr talks to the default session and "w3" may be another session's workspace.
        let env = s.herdrSocket.isEmpty ? [:] : ["HERDR_SOCKET_PATH": s.herdrSocket]
        if !s.herdrWorkspace.isEmpty { run(herdr, ["workspace", "focus", s.herdrWorkspace], env: env) }
        if !s.herdrTab.isEmpty { run(herdr, ["tab", "focus", s.herdrTab], env: env) }
    }
}

func ago(_ ts: Double) -> String {
    let m = Int((Date().timeIntervalSince1970 - ts) / 60)
    if m < 1 { return "now" }
    if m < 60 { return "\(m)m" }
    return "\(m / 60)h\(String(format: "%02d", m % 60))m"
}

final class Store: ObservableObject {
    @Published var sessions: [Session] = []
    @Published var dragging: Session? {
        didSet { dragStarted = Date() }
    }
    private var dragStarted = Date()
    func dragStartedNow() { dragStarted = Date() }
    @Published var showManual = false
    // Switch mode (⌘⌥S): type a number, Enter jumps. selection is an index into `ordered`.
    @Published var picking = false
    @Published var typed = ""
    @Published var selection = 0
    @Published var folded = Set(UserDefaults.standard.stringArray(forKey: "folded") ?? [])

    @Published var draggingGroup: String?
    @Published var groupOrder = UserDefaults.standard.stringArray(forKey: "groupOrder") ?? []
    @Published var bgOpacity: Double = UserDefaults.standard.object(forKey: "bgOpacity") as? Double ?? 0.92 {
        didSet { UserDefaults.standard.set(bgOpacity, forKey: "bgOpacity") }
    }

    // Projects Jin dragged into place first, the rest in order of their first agent.
    var groups: [(name: String, members: [Session])] {
        var out: [(name: String, members: [Session])] = []
        for s in sessions where !isHidden(s) {
            let p = project(s)
            if let i = out.firstIndex(where: { $0.name == p }) { out[i].members.append(s) } else { out.append((p, [s])) }
        }
        let rank = { (n: String) in self.groupOrder.firstIndex(of: n) ?? Int.max }
        return out.enumerated().sorted {
            let a = rank($0.element.name), b = rank($1.element.name)
            return a != b ? a < b : $0.offset < $1.offset
        }.map { $0.element }
    }
    func moveGroup(_ from: String, before to: String) {
        var names = groups.map { $0.name }
        guard let i = names.firstIndex(of: from), let j = names.firstIndex(of: to), i != j else { return }
        names.move(fromOffsets: IndexSet(integer: i), toOffset: j > i ? j + 1 : j)
        // Keep projects that have no agents open right now in the saved list.
        groupOrder = names + groupOrder.filter { !names.contains($0) }
        UserDefaults.standard.set(groupOrder, forKey: "groupOrder")
    }
    // Hidden agents still update; they just sit in a folded HIDDEN section without a number.
    @Published var hidden = Set(UserDefaults.standard.stringArray(forKey: "hidden") ?? [])
    func isHidden(_ s: Session) -> Bool { hidden.contains(orderKey(s)) }
    var hiddenSessions: [Session] { sessions.filter(isHidden) }
    func toggleHidden(_ s: Session) {
        let k = orderKey(s)
        if hidden.contains(k) { hidden.remove(k) } else { hidden.insert(k) }
        UserDefaults.standard.set(Array(hidden), forKey: "hidden")
    }
    // HIDDEN starts folded; every other project starts open.
    func isFolded(_ name: String) -> Bool {
        name == "HIDDEN" ? !folded.contains(name) : folded.contains(name)
    }

    // Display order (grouped) drives the ⌘⌥1…9 numbers, folded groups included.
    var ordered: [Session] { groups.flatMap { $0.members } }
    func number(_ s: Session) -> Int { (ordered.firstIndex { $0.id == s.id } ?? 99) + 1 }
    func toggleFold(_ name: String) {
        if folded.contains(name) { folded.remove(name) } else { folded.insert(name) }
        UserDefaults.standard.set(Array(folded), forKey: "folded")
    }
    @Published var fontSize: Double = UserDefaults.standard.object(forKey: "fontSize") as? Double ?? 13 {
        didSet { UserDefaults.standard.set(fontSize, forKey: "fontSize") }
    }
    private var timer: Timer?
    init() {
        reload()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.reload() }
    }
    func reload() {
        // A drag dropped outside the panel never calls performDrop; give up on it after 10s.
        if dragging != nil && Date().timeIntervalSince(dragStarted) > 10 { dragging = nil }
        if draggingGroup != nil && Date().timeIntervalSince(dragStarted) > 10 { draggingGroup = nil }
        if dragging == nil { sessions = loadSessions() } // don't reshuffle under the cursor mid-drag
    }
    func move(_ from: Session, before to: Session) {
        guard let i = sessions.firstIndex(where: { $0.id == from.id }),
              let j = sessions.firstIndex(where: { $0.id == to.id }), i != j else { return }
        sessions.move(fromOffsets: IndexSet(integer: i), toOffset: j > i ? j + 1 : j)
        saveOrder(sessions)
    }
}

struct RowDrop: DropDelegate {
    let target: Session
    let store: Store
    func dropEntered(info: DropInfo) {
        if let d = store.dragging { withAnimation(.easeInOut(duration: 0.15)) { store.move(d, before: target) } }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { store.dragging = nil; store.draggingGroup = nil; return true }
}

// "JIN/BYM" -> project "JIN", label "BYM". Names without "/" go under "OTHER".
func project(_ s: Session) -> String {
    guard let r = s.name.range(of: "/") else { return "OTHER" }
    return String(s.name[..<r.lowerBound]).trimmingCharacters(in: .whitespaces).uppercased()
}
func shortName(_ s: Session) -> String {
    guard let r = s.name.range(of: "/") else { return s.name }
    return String(s.name[r.upperBound...]).trimmingCharacters(in: .whitespaces)
}

struct GroupHeader: View {
    let name: String
    let members: [Session]
    @ObservedObject var store: Store
    var body: some View {
        let f = store.fontSize
        let folded = store.isFolded(name)
        // Collapsed groups still show what needs attention.
        let counts = ["waiting", "error", "working", "done"].compactMap { st -> String? in
            let n = members.filter { $0.state == st }.count
            return n > 0 ? "\(icons[st]!)\(n)" : nil
        }.joined(separator: " ")
        HStack(spacing: 6) {
            Text(folded ? "▸" : "▾").font(.system(size: f - 2)).foregroundColor(.secondary).frame(width: f - 3)
            Text("\(name) (\(members.count))").font(.system(size: f - 1, weight: .bold)).foregroundColor(.secondary)
            Spacer(minLength: 4)
            Text(counts).font(.system(size: f - 2))
        }
        .padding(.top, 4)
        .opacity(store.draggingGroup == name ? 0.4 : 1)
        .contentShape(Rectangle())
        .onTapGesture { store.toggleFold(name) }
        .onDrag {
            store.draggingGroup = name
            store.dragStartedNow()
            return NSItemProvider(object: "group:\(name)" as NSString)
        }
        .onDrop(of: [.text], delegate: GroupDrop(target: name, store: store))
        .help("Click to fold, drag to reorder projects")
    }
}

struct GroupDrop: DropDelegate {
    let target: String
    let store: Store
    func dropEntered(info: DropInfo) {
        if let g = store.draggingGroup { withAnimation(.easeInOut(duration: 0.15)) { store.moveGroup(g, before: target) } }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { store.draggingGroup = nil; store.dragging = nil; return true }
}

struct Row: View {
    let index: Int
    let s: Session
    @ObservedObject var store: Store
    var body: some View {
        let f = store.fontSize
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Text((1...9).contains(index) ? "\(index)" : " ").font(.system(size: f - 3, design: .monospaced))
                    .foregroundColor(.secondary).frame(width: f - 3)
                Text(icons[s.state] ?? "⚪️").font(.system(size: f)).frame(width: f + 5)
                Text(shortName(s)).font(.system(size: f, weight: s.state == "idle" ? .regular : .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(ago(s.since)) · \(s.host)").font(.system(size: f - 2)).foregroundColor(.secondary)
            }
            if !s.lastPrompt.isEmpty {
                Text(s.lastPrompt).font(.system(size: f - 2)).foregroundColor(.secondary)
                    .lineLimit(1).padding(.leading, 2 * f + 8)
            }
        }
        .opacity(store.dragging?.id == s.id ? 0.4 : 1)
        .background(store.picking && store.number(s) == store.selection + 1
                    ? RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.35)) : nil)
        .contentShape(Rectangle())
        .onTapGesture { jump(s); store.reload() }
        .onDrag {
            store.dragging = s
            return NSItemProvider(object: s.id as NSString)
        }
        .onDrop(of: [.text], delegate: RowDrop(target: s, store: store))
        .contextMenu {
            Button(store.isHidden(s) ? "Show in list" : "Hide from list") { store.toggleHidden(s) }
        }
        .help("Click to open, drag to reorder, right-click to hide")
    }
}

let manual = """
Status
🔴 Needs you (permission or question)
⏳ Working   ✅ Done   ⚠️ Error   ⚪️ Idle

Projects
Name agents PROJECT/agent (e.g. JIN/BYM) to group them
Click a project header: fold / unfold
Names without "/" go under OTHER

Mouse
Click a row: open that agent (Orca tab + Herdr tab)
Click a ✅ row: also marks it seen
Drag a row: change the order (remembered)
Drag a project header: change the project order
Drag the bar at the top: move the panel
Drag an edge: resize
Right-click a row: hide from list / show in list
  (hidden agents keep updating under HIDDEN, no number)
Right-click the background: Quit

Keyboard
⌘⌥A   show / hide the panel
⌘⌥1…9   open agent number 1…9
⌘⌥S   switch mode: type any number (10, 12…), Enter
      ↑↓ to pick, Backspace to fix, Esc to cancel

Bottom bar
◐ slider   background transparency
A− / A+   font size
?   this manual

Tips
Name each agent with /rename <name>
An agent appears after its next message
Starts at login (LaunchAgent)
"""

// AppKit view that hands a mouse-down to the window's own move loop.
final class MoveHandleView: NSView {
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}

struct MoveHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { MoveHandleView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct PanelView: View {
    @ObservedObject var store: Store
    var body: some View {
        let f = store.fontSize
        VStack(spacing: 0) {
            ZStack {
                MoveHandle()
                Capsule().fill(Color.secondary.opacity(0.5)).frame(width: 36, height: 4)
                    .allowsHitTesting(false)
            }
            .frame(height: 14)
            .help("Drag here to move the panel")
            if store.picking {
                Text("Switch to: \(store.typed.isEmpty ? "_" : store.typed)   Enter go · ↑↓ · Esc cancel")
                    .font(.system(size: f - 1, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
            }
            ScrollView {
                if store.showManual {
                    Text(manual).font(.system(size: f - 1)).textSelection(.enabled)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        if store.sessions.isEmpty {
                            Text("No agents yet").font(.system(size: f - 1)).foregroundColor(.secondary)
                        }
                        ForEach(store.groups, id: \.name) { g in
                            GroupHeader(name: g.name, members: g.members, store: store)
                            if !store.isFolded(g.name) {
                                ForEach(g.members) { s in
                                    Row(index: store.number(s), s: s, store: store).padding(.leading, 8)
                                }
                            }
                        }
                        let hiddenList = store.hiddenSessions
                        if !hiddenList.isEmpty {
                            GroupHeader(name: "HIDDEN", members: hiddenList, store: store)
                            if !store.isFolded("HIDDEN") {
                                ForEach(hiddenList) { s in
                                    Row(index: 0, s: s, store: store).padding(.leading, 8).opacity(0.6)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Dropping outside any row still ends the drag.
                    .onDrop(of: [.text], isTargeted: nil) { _ in
                        store.dragging = nil; store.draggingGroup = nil; return true
                    }
                }
            }
            HStack(spacing: 12) {
                Text("🔴 Needs you  ⏳ Working  ✅ Done  ⚪️ Idle")
                    .font(.system(size: 10)).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                Text("◐").help("Background transparency")
                Slider(value: $store.bgOpacity, in: 0.05...1).controlSize(.mini).frame(width: 60)
                Button("A−") { store.fontSize = max(9, store.fontSize - 1) }
                Button("A+") { store.fontSize = min(24, store.fontSize + 1) }
                Button(store.showManual ? "✕" : "?") { store.showManual.toggle() }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(.secondary)
            .padding(.horizontal, 12).padding(.bottom, 8).padding(.top, 2)
        }
    }
}

// Global hotkeys via Carbon: no Accessibility permission needed.
var hotkeyAction: ((UInt32) -> Void)?

// Debug trail for hotkeys and jumps: ~/Library/Logs/AgentPanel.log
func log(_ msg: String) {
    let path = NSHomeDirectory() + "/Library/Logs/AgentPanel.log"
    let line = "\(Date()) \(msg)\n"
    if let h = FileHandle(forWritingAtPath: path) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile()
    } else {
        try? line.write(toFile: path, atomically: true, encoding: .utf8)
    }
}

func registerHotkeys() {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
        var hk = EventHotKeyID()
        GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                          nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
        log("hotkey pressed id=\(hk.id)")
        hotkeyAction?(hk.id)
        return noErr
    }, 1, &spec, nil, nil)
    let mods = UInt32(cmdKey | optionKey)
    let sig = OSType(0x4147_5054) // "AGPT"
    var ref: EventHotKeyRef?
    // id 0 = toggle (A), ids 1…9 = number keys, id 10 = switch mode (S).
    let st = RegisterEventHotKey(UInt32(kVK_ANSI_A), mods, EventHotKeyID(signature: sig, id: 0), GetApplicationEventTarget(), 0, &ref)
    log("register A status=\(st)")
    let stS = RegisterEventHotKey(UInt32(kVK_ANSI_S), mods, EventHotKeyID(signature: sig, id: 10), GetApplicationEventTarget(), 0, &ref)
    log("register S status=\(stS)")
    let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                  kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
    for (i, key) in digits.enumerated() {
        let st = RegisterEventHotKey(UInt32(key), mods, EventHotKeyID(signature: sig, id: UInt32(i + 1)),
                                     GetApplicationEventTarget(), 0, &ref)
        log("register \(i + 1) status=\(st)")
    }
}

// A non-activating panel normally refuses keyboard focus; switch mode needs it.
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: KeyPanel!
    var previousApp: NSRunningApplication?
    var keyMonitor: Any?
    let store = Store()
    var opacitySub: AnyCancellable?

    func applicationDidFinishLaunching(_ note: Notification) {
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 300),
                        styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless, .resizable],
                        backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        // Only the top handle moves the panel, so dragging rows reorders without dragging the window.
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.minSize = NSSize(width: 220, height: 80)

        // Background (blur) and text are separate layers so the slider fades only the background.
        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = 10
        container.layer?.masksToBounds = true

        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active

        let host = NSHostingView(rootView: PanelView(store: store))
        for v in [blur, host] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(v)
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                v.topAnchor.constraint(equalTo: container.topAnchor),
                v.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
        }
        panel.contentView = container
        opacitySub = store.$bgOpacity.sink { blur.alphaValue = $0 }

        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Agent Panel", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        container.menu = menu

        // Start top-right; afterwards the last size and position are remembered.
        if !panel.setFrameUsingName("AgentPanelV2"), let screen = NSScreen.main {
            let v = screen.visibleFrame
            panel.setFrame(NSRect(x: v.maxX - 360, y: v.maxY - 320, width: 340, height: 300), display: true)
        }
        panel.setFrameAutosaveName("AgentPanelV2")
        panel.orderFrontRegardless()

        hotkeyAction = { [weak self] id in
            guard let self else { return }
            if id == 0 {
                if self.panel.isVisible { self.panel.orderOut(nil) } else { self.panel.orderFrontRegardless() }
                return
            }
            if id == 10 { self.startPick(); return }
            self.store.reload()
            let i = Int(id) - 1
            let list = self.store.ordered
            log("jump index=\(i) of \(list.count)\(i < list.count ? " -> " + list[i].name : "")")
            if i < list.count { jump(list[i]) }
        }
        registerHotkeys()
    }

    func startPick() {
        store.reload()
        previousApp = NSWorkspace.shared.frontmostApplication
        store.typed = ""
        store.selection = 0
        store.picking = true
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, self.store.picking else { return e }
                self.handlePickKey(e)
                return nil
            }
        }
    }

    func endPick(restoreFocus: Bool) {
        store.picking = false
        store.typed = ""
        if restoreFocus { previousApp?.activate() }
    }

    func handlePickKey(_ e: NSEvent) {
        let list = store.ordered
        switch e.keyCode {
        case 53: endPick(restoreFocus: true) // Esc
        case 36, 76: // Return, keypad Enter
            let i = store.selection
            endPick(restoreFocus: false)
            log("switch index=\(i) of \(list.count)")
            if i < list.count { jump(list[i]) }
        case 125: store.selection = min(store.selection + 1, max(list.count - 1, 0)); store.typed = "" // ↓
        case 126: store.selection = max(store.selection - 1, 0); store.typed = "" // ↑
        case 51: // Backspace
            store.typed = String(store.typed.dropLast())
            if let n = Int(store.typed), n >= 1, n <= list.count { store.selection = n - 1 }
        default:
            guard let c = e.charactersIgnoringModifiers, c.count == 1, c.first!.isNumber else { return }
            let t = store.typed + c
            if let n = Int(t), n >= 1, n <= list.count { store.typed = t; store.selection = n - 1 }
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // no Dock icon
let delegate = AppDelegate()
app.delegate = delegate
app.run()
