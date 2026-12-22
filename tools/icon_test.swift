
let app = URL(fileURLWithPath:CommandLine.arguments[1])
for variant in ["Midnight","Violet","Cream","Icon"] {
    guard let image = NSImage(contentsOf:app.appendingPathComponent("Contents/Resources/Media/"+variant+".png")) else { fatalError("Missing icon") }
    precondition(FinderIcon.apply(variant == "Icon" ? nil : image,to:app),"Finder rejected "+variant)
    print("Finder icon accepted",variant)
}
