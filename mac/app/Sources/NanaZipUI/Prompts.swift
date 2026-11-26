import NanaZipKit
import SwiftUI

struct PasswordSheet: View {
    let archiveName: String
    let reply: (String?) -> Void
    @State private var password = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 28)).foregroundStyle(.tint).frame(width: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Enter the password for “\(archiveName)”").font(.headline)
                    Text("The contents of this archive are encrypted.").font(.callout).foregroundStyle(.secondary)
                }
            }
            SecureField("Password", text: $password)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if !password.isEmpty { reply(password) } }
            HStack {
                Spacer()
                Button("Cancel") { reply(nil) }.keyboardShortcut(.cancelAction)
                Button("OK") { reply(password) }.keyboardShortcut(.defaultAction).disabled(password.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
        .interactiveDismissDisabled()
    }
}

struct OverwriteSheet: View {
    let prompt: OverwritePrompt
    let reply: (OverwriteAnswer) -> Void
    @State private var applyToAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                FileIcon(name: name, isDirectory: false, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text("“\(name)” already exists in this location").font(.headline)
                    Text("Do you want to replace it with the one from the archive?")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                row(String(localized: "Existing"), prompt.existing)
                row(String(localized: "From archive"), prompt.incoming)
            }
            .font(.callout)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))

            Toggle("Apply to all", isOn: $applyToAll)
            HStack {
                Button("Stop") { reply(.cancel) }.keyboardShortcut(.cancelAction)
                Spacer()
                // The engine keeps renaming for the rest of the run once asked.
                Button("Keep Both") { reply(.keepBoth) }
                    .help("Rename the extracted files that would replace existing ones")
                Button("Skip") { reply(applyToAll ? .skipAll : .skip) }
                Button("Replace") { reply(applyToAll ? .replaceAll : .replace) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .interactiveDismissDisabled()
    }

    private var name: String { (prompt.existing.path as NSString).lastPathComponent }

    private func row(_ title: String, _ side: OverwritePrompt.Side) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(Format.bytes(side.size)).monospacedDigit()
            Text(Format.date(side.modified)).foregroundStyle(.secondary)
        }
    }
}

struct FailuresSheet: View {
    let report: OperationReport
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(report.summary.failures.count == 1
                 ? String(localized: "1 item could not be processed")
                 : String(localized: "\(report.summary.failures.count.formatted()) items could not be processed"))
                .font(.headline)
            List(report.summary.failures) { failure in
                VStack(alignment: .leading, spacing: 2) {
                    Text(failure.path ?? String(localized: "Archive")).lineLimit(1).truncationMode(.middle)
                    Text(EngineText.localized(failure.message)).font(.callout).foregroundStyle(.secondary)
                }
            }
            .listStyle(.bordered)
            .frame(minHeight: 160)
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: 320)
    }
}

/// The failures list as its own view, for rendering outside a sheet.
public struct FailuresSheetPreview: View {
    let report: OperationReport
    public init(report: OperationReport) { self.report = report }
    public var body: some View { FailuresSheet(report: report) }
}
