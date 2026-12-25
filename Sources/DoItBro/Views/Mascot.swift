import SwiftUI

struct Mascot: View {
    let size: CGFloat

    var body: some View {
        Group {
            if let image = AppAssets.bullNSImage(size: NSSize(width: size, height: size)) {
                Image(nsImage: image)
                    .resizable()
                    .frame(width: size, height: size)
            } else {
                Text("🐂")
                    .font(.system(size: size * 0.8))
            }
        }
    }
}
