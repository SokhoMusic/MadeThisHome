import SwiftUI

extension Dev {
    var isMotionChannel:Bool {
        guard kind.hasPrefix("sensor") else { return false }
        let label = name.lowercased()
        return kind.contains("motion") || kind.contains("presence") || reportedMetrics.contains("motion")
            || reportedMetrics.contains("presence") || label.contains("движен") || label.contains("присутств")
            || label.hasPrefix("зона ")
    }
}

struct MotionChannels:View {
    let devices:[Dev]
    let expand:()->Void
    var body:some View {
        Button(action:expand) {
            VStack(alignment:.leading,spacing:7) {
                HStack {
                    Image(systemName:"figure.walk.motion").foregroundStyle(purple)
                    Spacer()
                    Image(systemName:"chevron.down").font(.caption)
                }
                Text("Движение").font(.headline)
                Text("Датчики и зоны").font(.caption).foregroundStyle(.secondary)
                if devices.contains(where:{ !$0.online }) {
                    Text("Есть без связи").font(.caption).foregroundStyle(.orange)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding().card()
        }.buttonStyle(.plain)
    }
}
