import AppKit
import NanaZipKit
import SwiftUI

/// The strip under the table: where you are, what is running, or how the
/// last operation went.
struct BottomBar: View {
    @Bindable var session: ArchiveSession
    var showFailures: (OperationReport) -> Void

    var body: some View {
        Group {
            if let activity = session.activity {
                ActivityBar(activity: activity)
            } else if let report = session.report {
                ReportBar(report: report, showFailures: { showFailures(report) }, dismiss: { session.report = nil })
            } else {
                HStack(spacing: 8) {
                    PathBar(session: session)
                    Spacer(minLength: 8)
                    StatusLine(session: session)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(.bar)
    }
}

struct ActivityBar: View {
    let activity: Activity

    var body: some View {
        HStack(spacing: 10) {
            Text(title).fontWeight(.medium)
            FractionBar(fraction: activity.progress?.fraction ?? 0).frame(width: 180)
            if let path = activity.progress?.currentPath {
                Text((path as NSString).lastPathComponent)
                    .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if let progress = activity.progress, progress.totalBytes > 0 {
                Text("\(Format.bytes(progress.completedBytes)) of \(Format.bytes(progress.totalBytes))")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            Button {
                activity.cancel()
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .help("Stop")
        }
        .font(.callout)
    }

    private var title: String {
        switch activity.kind {
        case .extracting: String(localized: "Extracting")
        case .testing: String(localized: "Testing")
        case .preparingPreview: String(localized: "Preparing Preview")
        case .compressing: String(localized: "Compressing")
        }
    }
}

struct ReportBar: View {
    let report: OperationReport
    var showFailures: () -> Void
    var dismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(succeeded ? .green : .orange)
            Text(message).lineLimit(1)
            Spacer(minLength: 8)
            if !report.summary.failures.isEmpty {
                Button("Details…", action: showFailures)
            }
            if succeeded, report.kind == .extracting || report.kind == .compressing, let destination = report.destination {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([destination]) }
            }
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .help("Dismiss")
        }
        .font(.callout)
        .controlSize(.small)
    }

    private var succeeded: Bool { report.summary.outcome == .completed }

    private var message: String {
        let summary = report.summary
        let files = Format.files(summary.fileCount)
        switch (summary.outcome, report.kind) {
        case (.completed, .testing):
            return String(localized: "No errors found in \(files)")
        case (.completed, .compressing):
            return String(localized: "Compressed \(files) into “\(report.destination?.lastPathComponent ?? "")”")
        case (.completed, _):
            return String(localized: "Extracted \(files), \(Format.bytes(report.requestedBytes))")
        case (.wrongPassword, _):
            return String(localized: "Wrong password")
        default:
            return summary.failures.count == 1
                ? String(localized: "Finished with 1 error")
                : String(localized: "Finished with \(summary.failures.count.formatted()) errors")
        }
    }
}
