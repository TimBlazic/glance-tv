import SwiftUI

struct PhonePage: View {
    let dashboard: Dashboard
    @State private var isChoosing = false
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        let folder = dashboard.linkFolder
        Page(title: "FROM IPHONE", text: "Send links to the TV from the share sheet of your iPhone.") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Pick a folder in iCloud Drive. A shortcut on your iPhone saves links there, and this Mac sends each one to the TV and moves its file to the folder Done.")
                Text("Only links to YouTube and Apple Music are taken. Other files stay as they are.")
                if let folder { Text("Folder: \(folder.lastPathComponent)").font(.text(16, .medium)).padding(.top, 8) }
                if let problem = dashboard.linkFolderProblem { Text(problem).foregroundStyle(Color.peach) }
            }
            .padding(.top, 24)
        } footer: {
            if dashboard.choices.linkFolder != nil { Button("Turn off") { dashboard.removeLinkFolder() }.buttonStyle(Pill()) }
            Spacer()
            Button(folder == nil ? "Pick a folder" : "Change") { isChoosing = true }.buttonStyle(Pill(isMain: folder == nil))
            if folder != nil {
                Button("Done") { dismissWindow(id: "setup") }.buttonStyle(Pill(isMain: true)).keyboardShortcut(.defaultAction)
            }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            if let url = try? result.get() { dashboard.setLinkFolder(url) }
        }
    }
}
