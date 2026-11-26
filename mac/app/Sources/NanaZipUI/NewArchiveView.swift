import AppKit
import NanaZipKit
import SwiftUI

extension CompressionLevel {
    var title: String {
        switch self {
        case .store: String(localized: "Store (no compression)")
        case .fastest: String(localized: "Fastest")
        case .fast: String(localized: "Fast")
        case .normal: String(localized: "Normal")
        case .maximum: String(localized: "Maximum")
        case .ultra: String(localized: "Ultra")
        }
    }
}

/// Everything inside a New Archive window.
public struct NewArchiveView: View {
    @Bindable var session: CreationSession
    var chooseInputs: () -> Void
    var create: () -> Void
    var close: () -> Void
    @State private var failuresShown: OperationReport?
    @State private var isDropTarget = false

    public init(session: CreationSession, chooseInputs: @escaping () -> Void, create: @escaping () -> Void,
                close: @escaping () -> Void) {
        self.session = session
        self.chooseInputs = chooseInputs
        self.create = create
        self.close = close
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                inputs.frame(minWidth: 280, maxWidth: .infinity)
                Divider()
                options.frame(width: 330)
            }
            Divider()
            footer
        }
        .frame(minWidth: 680, minHeight: 420)
        .disabled(false)
        .sheet(item: $failuresShown) { FailuresSheet(report: $0) }
    }

    private var inputs: some View {
        VStack(spacing: 0) {
            List(session.inputs, id: \.self, selection: $session.selection) { url in
                HStack(spacing: 8) {
                    Image(nsImage: FileKind.icon(forFileAt: url))
                        .resizable().interpolation(.high).frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Text((url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                    }
                }
                .padding(.vertical, 2)
            }
            .onDeleteCommand { session.removeSelection() }
            .overlay {
                if session.inputs.isEmpty {
                    ContentUnavailableView(
                        "Nothing to Compress Yet", systemImage: "square.and.arrow.down.on.square",
                        description: Text("Drop files and folders here, or click + to choose them."))
                }
            }
            .overlay {
                if isDropTarget {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 3).padding(4)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                session.add(urls)
                return !urls.isEmpty
            } isTargeted: {
                isDropTarget = $0
            }
            Divider()
            HStack(spacing: 0) {
                Button(action: chooseInputs) { Image(systemName: "plus").frame(width: 24, height: 20) }
                    .help("Add files or folders")
                Button { session.removeSelection() } label: { Image(systemName: "minus").frame(width: 24, height: 20) }
                    .disabled(session.selection.isEmpty)
                    .help("Remove the selected items")
                Spacer()
                Text(Format.items(session.inputs.count)).font(.callout).foregroundStyle(.secondary)
                    .padding(.trailing, 10)
            }
            .buttonStyle(.borderless)
            .padding(.leading, 6)
            .frame(height: 28)
            .background(.bar)
        }
        .disabled(session.isBusy)
    }

    private var options: some View {
        Form {
            Section {
                Picker("Format", selection: $session.format) {
                    ForEach(ArchiveFormat.all) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                if !session.format.methods.isEmpty {
                    Picker("Method", selection: $session.method) {
                        ForEach(session.format.methods) { Text($0.name).tag(Optional($0)) }
                    }
                    .disabled(session.level == .store)
                    Picker("Level", selection: $session.level) {
                        ForEach(CompressionLevel.allCases) { Text($0.title).tag($0) }
                    }
                } else {
                    LabeledContent("Method") { Text("Files are stored without compression").foregroundStyle(.secondary) }
                }
            }
            if session.format.supportsPassword {
                Section("Encryption") {
                    SecureField("Password", text: $session.password, prompt: Text("None"))
                    SecureField("Verify", text: $session.passwordAgain)
                        .disabled(session.password.isEmpty)
                    if !session.passwordsMatch && !session.passwordAgain.isEmpty {
                        Label("The passwords don’t match", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange).font(.callout)
                    }
                    if session.format.supportsEncryptedNames {
                        Toggle("Also encrypt file names", isOn: $session.encryptsNames)
                            .disabled(session.password.isEmpty)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .disabled(session.isBusy)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let activity = session.activity {
                ActivityBar(activity: activity)
            } else if let report = session.report {
                ReportBar(report: report, showFailures: { failuresShown = report }, dismiss: { session.report = nil })
            } else {
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Create…", action: create).keyboardShortcut(.defaultAction).disabled(!session.canCreate)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(.bar)
    }
}
