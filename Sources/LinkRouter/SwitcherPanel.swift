import AppKit

final class SwitcherPanel: NSPanel {
    private let view: SwitcherView
    private let numbers: [Int]
    private let seconds: Double
    private let copy: () -> Bool
    private let done: (Int?, String) -> Void
    private var ticker: Timer?
    private var escapeKey: EscapeKey?
    private var began: TimeInterval = 0
    private var lastTick: TimeInterval = 0
    private var used: TimeInterval = 0
    private var pointerAtStart = NSPoint.zero
    private var pointerMoved = false
    private var finished = false
    private var proofBegan: TimeInterval?

    init(items: [SwitcherItem], defaultName: String, seconds: Double,
         copy: @escaping () -> Bool, done: @escaping (Int?, String) -> Void) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        view = SwitcherView(items: items, defaultName: defaultName, maxWidth: area.width - 40)
        numbers = items.map(\.number)
        self.seconds = seconds
        self.copy = copy
        self.done = done
        let size = view.frame.size
        let frame = NSRect(x: (area.midX - size.width / 2).rounded(),
                           y: (area.midY - size.height / 2).rounded(),
                           width: size.width, height: size.height)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        worksWhenModal = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        contentView = view
        view.onClick = { [weak self] index in self?.clicked(SwitcherPick(index: index, picked: "click")) }
        view.onCopy = { [weak self] in self?.clicked(SwitcherPick(index: nil, picked: "copy")) }
        view.onCoffee = { [weak self] in self?.clicked(SwitcherPick(index: nil, picked: "coffee")) }
    }

    override var canBecomeKey: Bool { true }

    override var canBecomeMain: Bool { false }

    func present() {
        began = ProcessInfo.processInfo.systemUptime
        lastTick = began
        pointerAtStart = NSEvent.mouseLocation
        orderFrontRegardless()
        makeKey()
        let timer = Timer(timeInterval: 1.0 / 60.0, target: self, selector: #selector(tick),
                          userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        let escape = EscapeKey { [weak self] in self?.take(SwitcherPick(index: nil, picked: "cancel")) }
        escape.listen()
        escapeKey = escape
    }

    private func clicked(_ pick: SwitcherPick) {
        let shown = ProcessInfo.processInfo.systemUptime - began
        guard began > 0, shown >= NSEvent.doubleClickInterval else { return }
        take(pick)
    }

    private func take(_ pick: SwitcherPick) {
        guard proofBegan == nil, !finished else { return }
        if pick.picked == "copy" { return beginProof() }
        finish(pick.index, pick.picked)
    }

    private func beginProof() {
        guard copy() else { return }
        proofBegan = ProcessInfo.processInfo.systemUptime
        showProof(after: 0)
    }

    private func showProof(after elapsed: TimeInterval) {
        let proof = SwitcherProof(elapsed: elapsed,
                                  reducesMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        view.proof = proof
        if proof.isOver { finish(nil, "copy") }
    }

    private var pointerPauses: Bool {
        let pointer = NSEvent.mouseLocation
        if !pointerMoved {
            pointerMoved = hypot(pointer.x - pointerAtStart.x, pointer.y - pointerAtStart.y) > 4
        }
        return pointerMoved && NSMouseInRect(pointer, frame, false)
    }

    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if let proofBegan { return showProof(after: now - proofBegan) }
        let step = now - lastTick
        lastTick = now
        let over = pointerPauses
        view.isPaused = over
        if over { return }
        used += step
        let left = seconds - used
        if left <= 0 {
            finish(nil, "timeout")
        } else {
            view.fraction = CGFloat(left / seconds)
        }
    }

    private func finish(_ index: Int?, _ picked: String) {
        guard !finished else { return }
        finished = true
        ticker?.invalidate()
        ticker = nil
        escapeKey?.stop()
        escapeKey = nil
        orderOut(nil)
        done(index, picked)
    }

    override func keyDown(with event: NSEvent) {
        if let pick = pick(for: event) { take(pick) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, let pick = pick(for: event) else { return super.performKeyEquivalent(with: event) }
        take(pick)
        return true
    }

    private func pick(for event: NSEvent) -> SwitcherPick? {
        SwitcherKey.pick(keyCode: event.keyCode, typed: event.charactersIgnoringModifiers,
                         isRepeat: event.isARepeat, modifiers: event.modifierFlags, numbers: numbers)
    }
}
