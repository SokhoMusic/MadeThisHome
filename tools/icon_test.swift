
let app = URL(fileURLWithPath:CommandLine.arguments[1])
let files = try FileManager.default.contentsOfDirectory(at:app.appendingPathComponent("Contents/Resources/Media"),includingPropertiesForKeys:nil)
let palette = files.filter{$0.pathExtension == "png"}.map{$0.deletingPathExtension().lastPathComponent}.filter{$0 != "Icon"}
precondition(palette.count == 17)
for variant in palette + ["Icon"] {
    guard let image = NSImage(contentsOf:app.appendingPathComponent("Contents/Resources/Media/"+variant+".png")) else { fatalError("Missing icon") }
    if variant == "Icon" {
        guard let tint = IconTint.icon(image,rgb:0x26CE92) else { fatalError("Tint failed") }
        precondition(FinderIcon.apply(tint,to:app))
        print("Finder icon accepted custom tint")
    }
    precondition(FinderIcon.apply(variant == "Icon" ? nil : image,to:app),"Finder rejected "+variant)
    print("Finder icon accepted",variant)
}
