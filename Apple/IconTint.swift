import Foundation

// The new mark is lavender on white. Use green as a coverage mask.
enum IconTint {
    static func render(_ rgba:inout [UInt8],rgb:Int) {
        let r = (rgb >> 16) & 255
        let g = (rgb >> 8) & 255
        let b = rgb & 255
        for offset in stride(from:0,to:rgba.count-3,by:4) {
            let weight = max(0,min(100,252-Int(rgba[offset+1])))
            rgba[offset] = UInt8(255-(255-r)*weight/100)
            rgba[offset+1] = UInt8(255-(255-g)*weight/100)
            rgba[offset+2] = UInt8(255-(255-b)*weight/100)
            rgba[offset+3] = 255
        }
    }
}
#if os(macOS)
import AppKit
extension IconTint {
    static func icon(_ image:NSImage,rgb:Int) -> NSImage? {
        let n = 1024
        guard let source = image.cgImage(forProposedRect:nil,context:nil,hints:nil),
              let space = CGColorSpace(name:CGColorSpace.sRGB) else { return nil }
        var rgba = [UInt8](repeating:255,count:n*n*4)
        let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
        let loaded = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data:raw.baseAddress,width:n,height:n,bitsPerComponent:8,bytesPerRow:4*n,space:space,bitmapInfo:flags) else { return false }
            context.draw(source,in:CGRect(x:0,y:0,width:1024,height:1024))
            return true
        }
        guard loaded else { return nil }
        render(&rgba,rgb:rgb)
        guard let provider = CGDataProvider(data:Data(rgba) as CFData),
              let result = CGImage(width:n,height:n,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:4*n,space:space,bitmapInfo:CGBitmapInfo(rawValue:flags),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else { return nil }
        return NSImage(cgImage:result,size:NSSize(width:1024,height:1024))
    }
}
#endif
