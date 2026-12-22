import SwiftUI
import ImageIO

enum Interior:Int, CaseIterable {
    case lounge,kitchen,bed,bath,kids,office,hall,balcony
    var title:String {
        ["Гостиная","Кухня","Спальня","Ванная","Детская","Кабинет","Прихожая","Балкон"][rawValue]
    }
    static func match(_ title:String) -> Interior {
        let keys:[[String]] = [
            ["гостин","зал","living"],["кух","столов","kitchen","dining"],
            ["спаль","bedroom"],["ванн","душ","туалет","сануз","bath","wc"],
            ["детск","kids","child","nursery"],["кабин","офис","рабоч","office","study"],
            ["прихож","корид","холл","hall","entrance"],["балкон","лоджи","террас","balcony","terrace"]
        ]
        let name = title.lowercased()
        return allCases.first { item in keys[item.rawValue].contains { name.contains($0) } } ?? .lounge
    }
    static func season(_ month:Int, south:Bool) -> String {
        ["Winter","Spring","Summer","Autumn"][((month + (south ? 6 : 0)) % 12)/3]
    }
    func image(_ season:String) -> CGImage? {
        guard let url = Bundle.main.url(forResource:season,withExtension:"jpg",subdirectory:"Media"),
              let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              let sheet = CGImageSourceCreateImageAtIndex(source,0,nil) else { return nil }
        let w = sheet.width/2, h = sheet.height/4
        return sheet.cropping(to:CGRect(x:w*(rawValue%2),y:h*(rawValue/2),width:w,height:h).insetBy(dx:12,dy:14))
    }
}

struct InteriorBackground:View {
    let room:Interior
    var blurAmount:CGFloat = 0
    @ObservedObject var sky = Sky.shared
    @State private var image:CGImage?
    var body:some View {
        let month = Calendar.current.component(.month,from:sky.now)
        let season = Interior.season(month,south:(sky.place?.latitude ?? 0)<0)
        let morning = Calendar.current.component(.hour,from:sky.now)<12
        let tint:Color = sky.dusk ? (morning ? .pink : .orange) : sky.day ? .clear : .indigo
        GeometryReader { geo in
            if let image {
                Image(decorative:image,scale:1).resizable().scaledToFill()
                    .frame(width:geo.size.width,height:geo.size.height)
                    .clipped().blur(radius:blurAmount,opaque:true)
                    .saturation(sky.day ? 1 : 0.65)
                    .brightness(sky.day || sky.dusk ? 0 : -0.32)
                    .overlay(tint.opacity(sky.dusk ? 0.25 : 0.34))
                    .overlay(LinearGradient(colors:[pageBG.opacity(0.9),pageBG.opacity(0.14)],startPoint:.top,endPoint:.center))
                    .clipped().animation(.easeInOut(duration:1),value:tint)
            }
        }.clipShape(RoundedRectangle(cornerRadius:24))
        .task(id:season+room.title) { image = room.image(season) }
    }
}
