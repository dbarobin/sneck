import AppKit
import SneckCore
import SwiftUI

struct AboutView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 124, height: 124).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: "Sneck").font(.system(size: 28, weight: .semibold))
                Text(tr("about.version", UpdateChecker.version)).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .padding(.top, 8)
            Text(tr("about.meaning")).foregroundStyle(.secondary).padding(.top, 4)

            VStack(spacing: 3) {
                Text(tr("about.usage")).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Text(tr("about.count", model.preferences.usageCount)).font(.system(size: 15, weight: .medium)).monospacedDigit()
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 13)
            .card()
            .padding(.top, 26)
            Spacer()

            HStack(spacing: 8) {
                Button(tr("about.repository")) { NSWorkspace.shared.open(Links.repository) }
                Button(tr("general.feedback")) { NSWorkspace.shared.open(Links.issues) }
                Button(tr("about.licenseButton")) { NSWorkspace.shared.open(Links.license) }
                Button { NSWorkspace.shared.open(Links.sponsors) } label: { Label(tr("donate.sponsor"), systemImage: "heart") }
                Button { NSWorkspace.shared.open(Links.donation) } label: { Label(tr("donate.action"), systemImage: "cup.and.saucer") }
            }
            Text(verbatim: "Copyright © 2026 Robin Wen · " + tr("about.mit"))
                .font(.system(size: 11)).foregroundStyle(.tertiary)
                .padding(.top, 14)
                .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferencesBackground()
    }
}
