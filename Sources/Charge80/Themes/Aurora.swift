import SwiftUI

private struct Aurora: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(0xE6F6FF), Color(0xC5D7FF), Color(0x9595EC),
                                    Color(0xC3C0FF), Color(0xBAD9FF)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors:[Color(0xF8EBFF),Color(0xE3CBFF).opacity(0.8),.clear],center: .init(x: 0.34, y: 0.21),
                           startRadius:0,endRadius:207)
            RadialGradient(colors:[Color(0x7DF9F2),.clear],center: .init(x: 0.93, y: 0.13),startRadius:12,endRadius:155)
            PlotCanvas(Theme.glass) { ctx, size in
                let w = size.width, h = size.height
                for i in 0..<4 {
                    let base = [175.0,272,344,512][i]
                    var wave = Path()
                    wave.move(to: .init(x:-4,y:base))
                    wave.addCurve(to: .init(x:w+8,y:base-60),
                                  control1:.init(x:w * 0.49, y: base + (i % 2 == 0 ? 148 : -220)),
                                  control2:.init(x:w * 0.63, y:base - (i % 2 == 0 ? 111 : 40)))
                    var sheet = wave
                    sheet.addLine(to:.init(x:w+8,y:h+3))
                    sheet.addLine(to:.init(x:-4,y:h+3))
                    sheet.closeSubpath()
                    let hues = [0x77A8FF,0xE4D8FF,0x9BE3FF,0xA991FB]
                    ctx.fill(sheet, with:.linearGradient(Gradient(colors:[Color(hues[i]).opacity(0.76), .white.opacity(0.12), .white.opacity(0)]),
                                                        startPoint:.init(x:w*0.5,y:base-70), endPoint:.init(x:w*0.5,y:base+180)))
                    ctx.stroke(wave, with:.linearGradient(Gradient(colors:[.white.opacity(0.12),.white.opacity(0.82),.white.opacity(0)]),
                                                          startPoint:.zero,endPoint:.init(x:w,y:0)), lineWidth:1.4)
                }
            }
            RadialGradient(colors:[Color(0xFAE5FF).opacity(0.8),.clear], center:.init(x: 0.01,y:0.72),startRadius:0,endRadius:137)
        }.allowsHitTesting(false)
    }
}

private struct CrystalBattery: View {
    let fraction: Double
    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 7)
                .fill(LinearGradient(colors: [.white,Color(0xA9C4FF),Color(0x708BDB),Color(0xC9D7F9)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 18, height: 32)
                .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(.white.opacity(0.8), lineWidth:1.4))
                .offset(x:118)
            RoundedRectangle(cornerRadius: 21)
                .fill(LinearGradient(colors:[.white.opacity(0.96),Color(0xD6E9FF),Color(0x96A6ED)],
                                     startPoint:.top, endPoint:.bottom))
                .frame(width: 126, height: 70)
                .overlay(RoundedRectangle(cornerRadius:21).strokeBorder(.white.opacity(0.92),lineWidth:1.6))
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(0x5E6BBB).opacity(0.3)).frame(width:114,height:58).offset(x:6)
            ZStack {
                RoundedRectangle(cornerRadius: 15)
                    .fill(LinearGradient(colors:[Color(0x43DCEF),Color(0x278FFF),Color(0x5554E6), Color(0x905FF6)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 15)
                    .fill(LinearGradient(colors: [.white.opacity(0.44),.clear,.clear,Color(0x092989).opacity(0.38)],
                                         startPoint:.top, endPoint:.bottom))
                RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.64), lineWidth: 1.2)
                Capsule().fill(.white.opacity(0.55)).frame(height: 2).padding(.horizontal, 12).offset(y: -22)
                Capsule().fill(.white.opacity(0.25)).frame(height: 1.4).padding(.horizontal, 12).offset(y: 23)
            }.frame(width: 112, height: 56)
                .mask(alignment: .leading) {
                    RoundedRectangle(cornerRadius: min(15, 56 * fraction)).frame(width: 112 * fraction)
                }.offset(x:7)
            Image(systemName:"bolt.fill").font(.system(size:36,weight:.bold))
                .foregroundStyle(.white)
                .shadow(color:Color(0x153A9F).opacity(0.35),radius:3,y:3)
                .frame(width:122)
            RoundedRectangle(cornerRadius: 19)
                .fill(LinearGradient(stops:[.init(color:.white.opacity(0.5),location:0),
                                           .init(color:.clear,location:0.28), .init(color:.clear,location:0.54),
                                           .init(color:.white.opacity(0.21),location:0.545),
                                           .init(color:.clear,location:0.76)],
                                     startPoint: .topLeading,endPoint:.bottomTrailing)).frame(width: 123,height: 67)
                .offset(x:1.5)
        }.frame(width: 137,height: 74).rotationEffect(.degrees(-12))
            .shadow(color:Color(0x364ABD).opacity(0.29),radius:10,x:1,y:12)
            .accessibilityHidden(true)
    }
}

private extension View {
    func pane() -> some View {
        self.padding(15)
            .background {
                RoundedRectangle(cornerRadius: 21)
                    .fill(LinearGradient(colors:[.white.opacity(0.77),.white.opacity(0.56)],
                                         startPoint:.topLeading,endPoint:.bottomTrailing))
                    .shadow(color:Color(0x4459A7).opacity(0.10),radius:10,y:5)
            }
            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white.opacity(0.84),lineWidth:1))
    }
}

extension ChargePanel {
    var glass: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 7).padding(.top, 4)
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    percent(55)
                    HStack(spacing: 4) {
                        Image(systemName: stateIcon).foregroundStyle(stateTint)
                        Text(stateText).font(.system(size:12.5, weight:.medium)).lineLimit(1).minimumScaleFactor(0.82).help(stateHelp)
                    }
                }
                Spacer()
                CrystalBattery(fraction: fraction)
            }.padding(.leading, 10).padding(.trailing, 16).frame(height: 117)
            controls.pane()
            Spacer(minLength: 10)
            VStack(spacing: 11) {
                thermalTitle
                HStack(spacing:6) {
                    ForEach(SensorGroup.allCases) { sensor in
                        let on = metric == sensor
                        Button { metric = sensor } label: {
                            VStack(spacing: 4) {
                                HStack(spacing: 4) {
                                    Image(systemName:sensor.symbol)
                                    Text(sensor.rawValue)
                                }.font(.system(size: 12, weight:.medium))
                                number(sensor,size:21)
                            }
                            .foregroundStyle(on ? Color.white : ink)
                            .frame(maxWidth:.infinity).frame(height:61)
                            .background {
                                if on {
                                    RoundedRectangle(cornerRadius: 15)
                                        .fill(LinearGradient(colors:[Color(0x477EF0),Color(0x5746CF)],startPoint:.topLeading,endPoint:.bottomTrailing))
                                        .shadow(color:accent.opacity(0.22),radius:5,y:3)
                                } else {
                                    RoundedRectangle(cornerRadius:15).fill(.white.opacity(0.58))
                                }
                            }
                        }.accessibilityAddTraits(on ? .isSelected : []).help(sensorHelp(sensor))
                    }
                }
                selectedTrend
                Rectangle().fill(.white).frame(height:1)
                fans
            }.pane()
        }.padding(14).frame(width: Self.size.width, height: Self.size.height).background(Aurora())
    }
}
