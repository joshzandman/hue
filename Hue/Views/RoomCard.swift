import SwiftUI

struct RoomCard: View {
    var group: HueGroup
    var selected: Bool
    var onSelect: () -> Void
    var onBrightness: (Double, Bool) -> Void
    var onToggle: () -> Void
    var onColor: (XYColor, Bool) -> Void
    var onTemperature: (Int, Bool) -> Void

    @State private var showColor = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ClayIconView(icon: group.icon, size: 40)
                Text(group.name)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(HueTheme.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            BrightnessDial(
                brightness: group.brightness,
                tint: group.swatch.color,
                isOn: group.isOn,
                onChange: onBrightness
            )
            .frame(width: 104, height: 104)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
            HStack(alignment: .center, spacing: 10) {
                ClayToggle(isOn: group.isOn, tint: group.swatch.color, action: onToggle)
                    .accessibilityLabel("\(group.name) power")
                VStack(alignment: .leading, spacing: 0) {
                    Text("Brightness")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                    Text(group.percentText)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(HueTheme.ink)
                Spacer(minLength: 0)
                Button {
                    onSelect()
                    showColor = true
                } label: {
                    Circle()
                        .fill(group.swatch.color.opacity(group.isOn ? 1 : 0.45))
                        .frame(width: 28, height: 28)
                        .shadow(color: group.swatch.color.opacity(0.35), radius: 3, y: 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(group.name) color")
                .popover(isPresented: $showColor, arrowEdge: .bottom) {
                    ColorEditor(group: group, onColor: onColor, onTemperature: onTemperature)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(HueTheme.card)
                .shadow(color: HueTheme.cardShadow(selected: selected), radius: selected ? 16 : 10, y: selected ? 8 : 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(
                    selected ? group.swatch.color.opacity(0.7) : Color.white.opacity(0.65),
                    lineWidth: selected ? 2 : 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .simultaneousGesture(TapGesture().onEnded(onSelect))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(group.name)
    }
}

struct ClayToggle: View {
    var isOn: Bool
    var tint: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? tint : HueTheme.trackOff)
                    .frame(width: 58, height: 32)
                    .shadow(color: Color(hex: 0xC9A48C).opacity(0.25), radius: 3, y: 2)
                Circle()
                    .fill(Color.white)
                    .frame(width: 26, height: 26)
                    .shadow(color: Color.black.opacity(0.08), radius: 1.5, y: 1)
                    .padding(3)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}
