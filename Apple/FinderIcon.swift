#if os(macOS)
import AppKit

enum FinderIcon {
    static func apply(_ image:NSImage?,to app:URL)->Bool {
        let workspace = NSWorkspace.shared
        guard workspace.setIcon(image,forFile:app.path,options:[]) else { return false }
        workspace.noteFileSystemChanged(app.path)
        return true
    }
}
#endif
