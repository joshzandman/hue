import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var drag = ReorderDragState()

    var body: some View {
        ZStack {
            HueTheme.canvas
                .ignoresSafeArea()
            Circle()
                .fill(Color(hex: 0xF6D5C2).opacity(0.85))
                .frame(width: 320, height: 320)
                .blur(radius: 50)
                .offset(x: 220, y: 160)
                .allowsHitTesting(false)
            VStack(spacing: 4) {
                Text("Hue")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(HueTheme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(WindowDragHandle())
                if model.connection == .online {
                    controls
                } else {
                    PairingView()
                }
            }
            .padding(.bottom, 12)
        }
        .frame(minWidth: 920, minHeight: 680)
        .background(WindowConfigurator())
        .alert(
            model.prompt?.title ?? "",
            isPresented: Binding(
                get: { model.prompt != nil },
                set: { if !$0 { model.prompt = nil } }
            ),
            presenting: model.prompt
        ) { prompt in
            switch prompt {
            case .deleteScene(let scene):
                Button("Delete", role: .destructive) {
                    model.deleteScene(scene)
                }
                Button("Cancel", role: .cancel) {}
            case .forgetBridge:
                Button("Forget", role: .destructive) {
                    model.forget()
                }
                Button("Cancel", role: .cancel) {}
            }
        } message: { prompt in
            Text(prompt.message)
        }
    }

    private var controls: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 18) {
                    roomGrid(width: min(geo.size.width - 48, 1060))
                    SceneStrip()
                    AllOffButton { model.allOff() }
                        .padding(.top, 2)
                        .padding(.bottom, 12)
                }
                .frame(width: min(geo.size.width - 36, 1080))
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
            }
            .scrollClipDisabled()
        }
    }

    private func roomGrid(width: CGFloat) -> some View {
        let count = width > 860 ? 3 : (width > 560 ? 2 : 1)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: count)
        return LazyVGrid(columns: columns, spacing: 16) {
            ForEach(model.groups) { group in
                RoomCard(
                    group: group,
                    selected: model.selectedGroupID == group.id,
                    onSelect: { model.select(group.id) },
                    onBrightness: { value, commit in
                        model.select(group.id)
                        model.setBrightness(group.id, value, commit: commit)
                    },
                    onToggle: {
                        model.select(group.id)
                        model.setOn(group.id, !group.isOn)
                    },
                    onColor: { xy, commit in
                        model.setColor(group.id, xy: xy, commit: commit)
                    },
                    onTemperature: { mirek, commit in
                        model.setTemperature(group.id, mirek: mirek, commit: commit)
                    }
                )
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: RoomFrameKey.self,
                            value: [group.id: geo.frame(in: .named("rooms"))]
                        )
                    }
                )
                .scaleEffect(drag.isDragging(group.id) ? 1.03 : 1)
                .shadow(color: drag.isDragging(group.id) ? Color(hex: 0xC9A48C).opacity(0.35) : .clear, radius: 16, y: 10)
                .offset(drag.offset(for: group.id))
                .zIndex(drag.isDragging(group.id) ? 3 : 0)
                .gesture(roomDrag(group))
            }
        }
        .coordinateSpace(name: "rooms")
        .onPreferenceChange(RoomFrameKey.self) { next in
            if framesChanged(drag.frames, next) {
                drag.frames = next
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: model.groups.map(\.id))
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
    }

    private func roomDrag(_ group: HueGroup) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named("rooms"))
            .onChanged { value in
                let ids = model.groups.map(\.id)
                model.isDragging = true
                if let destination = drag.update(
                    id: group.id,
                    translation: value.translation,
                    location: value.location,
                    ids: ids
                ), let from = ids.firstIndex(of: group.id), from != destination {
                    model.moveGroup(from: from, to: destination)
                }
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                    drag.session = nil
                }
                model.isDragging = false
            }
    }
}

struct PairingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack {
            Spacer()
            VStack(spacing: 16) {
                if model.connection.showsSpinner {
                    ProgressView()
                        .controlSize(.large)
                        .tint(HueTheme.inkSoft)
                }
                Text(model.connection.statusText)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(HueTheme.ink)
                    .multilineTextAlignment(.center)
                if case .pairing = model.connection {
                    Text("It’s the round button on top of the bridge.")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(HueTheme.inkSoft)
                }
                if case .offline = model.connection {
                    Button("Try again") { model.retry() }
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(HueTheme.ink)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.7)))
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 26)
            .frame(maxWidth: 420)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(HueTheme.card)
                    .shadow(color: HueTheme.cardShadow(selected: false), radius: 14, y: 8)
            )
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
}

struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { configure(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { configure(nsView.window) }
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = false
        window.backgroundColor = NSColor(srgbRed: 0.973, green: 0.929, blue: 0.894, alpha: 1)
    }
}
