import SwiftUI
import UsageCore

struct DiagnosticsView: View {
    let hotkeyOK: Bool
    let lastError: String?
    @State private var d = Diagnostics.collect()
    @State private var version: String?

    var body: some View {
        Form {
            LabeledContent("Claude Code") {
                if let p = d.claudePath {
                    Text(p).textSelection(.enabled)
                } else {
                    Text("Not found. Searched:\n" + d.searched.joined(separator: "\n"))
                        .foregroundStyle(.red).textSelection(.enabled)
                }
            }
            LabeledContent("CLI version", value: version ?? (d.claudePath == nil ? "—" : "…"))
            LabeledContent("Statusline feed") {
                switch d.statuslineInstalled {
                case true?: Text("Installed")
                case false?: Text("Not installed: statusLine in ~/.claude/settings.json doesn't run hud_tee.py")
                        .foregroundStyle(.red)
                case nil: Text("Can't read ~/.claude/settings.json").foregroundStyle(.red)
                }
            }
            LabeledContent("Feed file updated", value: d.feedAge.map(age) ?? "Never")
            LabeledContent("Hotkey ⌥U", value: hotkeyOK ? "Registered" : "Unavailable (in use by another app?)")
            LabeledContent("Last refresh error", value: lastError ?? "None")
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            guard let bin = UsageCLI.locate() else { return }
            let out = try? await UsageCLI.run(bin, arguments: ["--version"], timeout: 5)
            version = out?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Couldn't run claude --version"
        }
    }

    private func age(_ s: TimeInterval) -> String {
        s < 60 ? "Just now" : RelativeDateTimeFormatter().localizedString(fromTimeInterval: -s)
    }
}
