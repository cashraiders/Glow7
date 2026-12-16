import SwiftUI

struct AfterlotMark: View {
    var framed = false
    var body: some View {
        Canvas { context, size in
            let extent = min(size.width, size.height)
            context.translateBy(x: (size.width - extent) / 2, y: (size.height - extent) / 2)
            context.scaleBy(x: extent / 100, y: extent / 100)
            if framed {
                context.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: .linearGradient(
                    Gradient(colors: [Ink.raised, Ink.night, Ink.shade]), startPoint: .zero, endPoint: CGPoint(x: 60, y: 95)))
                context.translateBy(x: 10, y: 10)
                context.scaleBy(x: 0.8, y: 0.8)
            }
            drawSun(&context)
            drawMill(&context)
            drawBays(&context)
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }

    private func drawSun(_ c: inout GraphicsContext) {
        let path = Path(ellipseIn: CGRect(x: 5, y: 4, width: 90, height: 90))
        c.fill(path, with: .linearGradient(Gradient(colors: [Ink.sun, Ink.orange, Ink.ember]),
                                           startPoint: .init(x: 36, y: 5), endPoint: .init(x: 56, y: 67)))
        c.drawLayer { layer in
            layer.clip(to: path)
            for y in [37.0, 44.0, 51.0, 58.0] {
                layer.fill(Path(CGRect(x: 0, y: y, width: 100, height: 1.5)), with: .color(Ink.night))
            }
        }
    }

    private func drawMill(_ c: inout GraphicsContext) {
        var path = Path()
        path.move(to: .init(x: 0, y: 65))
        path.addLines([.init(x: 28, y: 48), .init(x: 28, y: 59), .init(x: 51, y: 45),
                       .init(x: 51, y: 57), .init(x: 70, y: 45), .init(x: 72, y: 22),
                       .init(x: 81, y: 22), .init(x: 84, y: 51), .init(x: 100, y: 61),
                       .init(x: 100, y: 89), .init(x: 53, y: 98), .init(x: 0, y: 87)])
        path.closeSubpath()
        c.fill(path, with: .color(Ink.night))
        var edge = Path()
        edge.addLines([.init(x: 4, y: 67), .init(x: 25, y: 54), .init(x: 25, y: 65),
                       .init(x: 48, y: 51), .init(x: 48, y: 63), .init(x: 71, y: 49),
                       .init(x: 94, y: 62)])
        c.stroke(edge, with: .color(Ink.text), style: StrokeStyle(lineWidth: 3.2, lineJoin: .round))
    }

    private func drawBays(_ c: inout GraphicsContext) {
        for i in 0..<4 {
            c.fill(Path(CGRect(x: 10 + i * 15, y: 71 - i, width: 9, height: 12 + i)),
                   with: .color(i == 3 ? Ink.sun : Ink.orange))
        }
        var side = Path()
        side.addLines([.init(x: 71, y: 56), .init(x: 89, y: 66), .init(x: 89, y: 80), .init(x: 71, y: 85)])
        side.closeSubpath()
        c.fill(side, with: .color(Ink.ember))
        c.fill(Path(CGRect(x: 6, y: 88, width: 61, height: 3)), with: .color(Ink.text))
    }
}

enum LotSignalBeta {
    static let bytes: [UInt8] = [50, 118, 111, 108]
}
