import SwiftUI

struct ExclusionsView: View {
    @Binding var excluded: Set<String>
    @State private var selection: String?
    @State private var confirmClear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("将鼠标移到这些应用的窗口时，滚轮保留系统行为。要添加应用，请切到该应用后在 DeskLilt 菜单栏选择「排除当前应用」。")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if excluded.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "minus.circle")
                        .font(.largeTitle)
                        .accessibilityHidden(true)
                    Text("暂无排除应用")
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(excluded.sorted(), id: \.self, selection: $selection) { id in
                    let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                    HStack(spacing: 10) {
                        if let url {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable()
                                .frame(width: 28, height: 28)
                        } else {
                            Image(systemName: "app.dashed").frame(width: 28)
                        }
                        VStack(alignment: .leading) {
                            if let url {
                                Text(FileManager.default.displayName(atPath: url.path))
                            }
                            Text(id).font(.caption).foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                    }
                    .tag(id)
                    .padding(.vertical, 3)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            HStack {
                Text("已排除 \(excluded.count) 个应用").foregroundStyle(.secondary)
                Spacer()
                Button("移除所选") {
                    guard let selection else { return }
                    excluded.remove(selection)
                    self.selection = nil
                }
                .disabled(selection.map { !excluded.contains($0) } ?? true)
                Button("清空全部…") { confirmClear = true }
                    .disabled(excluded.isEmpty)
            }
        }
        .padding(22)
        .alert("清空排除应用名单？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空全部", role: .destructive) {
                selection = nil
                excluded.removeAll()
            }
        } message: {
            Text("移除后，这些应用将使用当前滚轮设置。")
        }
    }
}
