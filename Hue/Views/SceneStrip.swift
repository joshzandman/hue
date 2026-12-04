import SwiftUI
import UniformTypeIdentifiers

struct SceneStrip: View {
    @Environment(AppModel.self) private var model
    @State private var hoveredID: String?
    @State private var draggingID: String?

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                line
                Text("Scenes")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(HueTheme.inkSoft)
                line
            }
            .padding(.horizontal, 8)

            if let group = model.selectedGroup {
                let scenes = model.scenes(for: group.id)
                if scenes.isEmpty {
                    Text("No scenes in \(group.name)")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(HueTheme.inkSoft)
                        .padding(.vertical, 12)
                } else {
                    FlowLayout(spacing: 14, rowSpacing: 14) {
                        ForEach(scenes) { scene in
                            scenePill(scene, active: model.activeSceneByGroup[group.id] == scene.id, groupID: group.id)
                        }
                    }
                    .animation(.spring(response: 0.32, dampingFraction: 0.84), value: scenes.map(\.id))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    private var line: some View {
        Rectangle()
            .fill(HueTheme.line)
            .frame(height: 1)
    }

    private func scenePill(_ scene: HueScene, active: Bool, groupID: String) -> some View {
        let tint = scene.swatch.color
        return ZStack(alignment: .topTrailing) {
            Button {
                model.recall(scene)
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(active ? tint.opacity(0.22) : Color.white.opacity(0.72))
                        ClayIconView(icon: scene.icon, size: 30)
                    }
                    .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(scene.name)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(HueTheme.ink)
                        if active {
                            Text("Active")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(tint.opacity(0.9)))
                        }
                    }
                    .padding(.trailing, 6)
                }
                .padding(.leading, 8)
                .padding(.trailing, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(active ? tint.opacity(0.16) : HueTheme.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(active ? tint.opacity(0.85) : Color.white.opacity(0.8), lineWidth: active ? 2 : 1)
                )
                .shadow(color: active ? tint.opacity(0.45) : Color(hex: 0xC9A48C).opacity(0.16), radius: active ? 12 : 6, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(scene.name)
            .accessibilityValue(active ? "Active" : "")
            .onDrag {
                draggingID = scene.id
                model.isDragging = true
                return NSItemProvider(object: scene.id as NSString)
            }
            .onDrop(
                of: [.utf8PlainText],
                delegate: SceneReorderDropDelegate(
                    sceneID: scene.id,
                    groupID: groupID,
                    model: model,
                    dragging: $draggingID
                )
            )
            if hoveredID == scene.id && draggingID == nil {
                Button {
                    model.prompt = .deleteScene(scene)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(HueTheme.coral))
                        .shadow(color: HueTheme.coral.opacity(0.35), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .offset(x: 6, y: -6)
                .accessibilityLabel("Delete \(scene.name)")
            }
        }
        .onHover { inside in
            hoveredID = inside ? scene.id : (hoveredID == scene.id ? nil : hoveredID)
            if inside {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
        .opacity(draggingID == scene.id ? 0.45 : 1)
    }
}

private struct SceneReorderDropDelegate: DropDelegate {
    var sceneID: String
    var groupID: String
    var model: AppModel
    var dragging: Binding<String?>

    func dropEntered(info: DropInfo) {
        guard let draggingID = dragging.wrappedValue, draggingID != sceneID else { return }
        let current = model.scenes(for: groupID)
        guard let from = current.firstIndex(where: { $0.id == draggingID }),
              let to = current.firstIndex(where: { $0.id == sceneID }),
              from != to else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
            model.moveScene(groupID: groupID, from: from, to: to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging.wrappedValue = nil
        model.isDragging = false
        return true
    }

    func validateDrop(info: DropInfo) -> Bool { true }
}

struct AllOffButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "power")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(HueTheme.coral)
                Text("All off")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(HueTheme.ink)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(
                Capsule()
                    .fill(HueTheme.card)
                    .shadow(color: Color(hex: 0xC9A48C).opacity(0.22), radius: 8, y: 4)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("All off")
        .onHover { inside in
            if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
    }
}
