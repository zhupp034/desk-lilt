import DeskLiltCore
import SwiftUI

struct ScrollSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle("启用滚轮增强", isOn: model.binding(\.scroll.isEnabled))
                Group {
                    Toggle("反转垂直滚动", isOn: model.binding(\.scroll.reverseVertical))
                    Toggle("反转水平滚动", isOn: model.binding(\.scroll.reverseHorizontal))
                }
                .disabled(!model.settings.scroll.isEnabled)
            } footer: {
                Text("触控板、Magic Mouse 和 ⌘ / Control 组合滚轮保持系统原有行为。")
            }
            Section {
                Toggle("启用平滑滚动", isOn: model.binding(\.scroll.smoothScrolling))
                Group {
                    slider("滚动步长", \.scroll.stepPixels, 15...100, by: 1, format: "%.0f px")
                    slider("平滑时长", \.scroll.durationSeconds, 0.10...0.60, by: 0.01, format: "%.2f s")
                    slider("连续加速", \.scroll.speedBoost, 1...2.5, by: 0.05, format: "%.2f×")
                }
                .disabled(!model.settings.scroll.smoothScrolling)
            } footer: {
                Text("按住 Shift 滚动滚轮即可横向滚动。")
            }
            .disabled(!model.settings.scroll.isEnabled)
        }
    }

    private func slider(
        _ title: String, _ path: WritableKeyPath<AppSettings, Double>,
        _ range: ClosedRange<Double>, by step: Double, format: String
    ) -> some View {
        let value = model.binding(path)
        let display = String(format: format, value.wrappedValue)
        // Keep step precision without drawing up to 86 tick marks.
        let quantized = Binding(
            get: { value.wrappedValue },
            set: { value.wrappedValue = ($0 / step).rounded() * step }
        )
        return HStack {
            Text(title).frame(width: 72, alignment: .leading)
            Slider(value: quantized, in: range)
                .accessibilityLabel(title)
                .accessibilityValue(display)
            Text(display)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)
        }
    }
}
