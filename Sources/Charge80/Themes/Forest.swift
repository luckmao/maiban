import SwiftUI

// Layered ridgelines, lake reflections and pines in the 392 × 190 pt header.
private struct Hills: View {
    var body: some View {
        PlotCanvas(Theme.forest) { c, size in
            let w = size.width, h = size.height
            var seed = UInt64(721)
            func unit() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 32) / Double(UInt32.max)
            }
            func box(_ x:Double,_ y:Double,_ dx:Double,_ dy:Double) -> Path {
                Path(CGRect(x:x,y:y,width:dx,height:dy))
            }
            c.fill(box(0,0,w,h), with:.linearGradient(Gradient(colors:[Color(0xE1EDDE),Color(0xF8F4E1),Color(0xFFF2D2)]),
                                                      startPoint:.zero,endPoint:.init(x:20,y:138)))
            let sun = CGPoint(x:264,y:83)
            c.fill(box(0,0,w,h), with:.radialGradient(Gradient(colors:[Color(0xFFE1A8),Color(0xFFE1A8).opacity(0)]),
                                                      center:sun,startRadius:8,endRadius:104))
            c.fill(Path(ellipseIn:CGRect(x:241, y:60, width:46,height:46)), with:.linearGradient(
                Gradient(colors:[Color(0xF5AB50),Color(0xFFCE88)]),startPoint:.init(x:0,y:61),endPoint:.init(x:0,y:106)))
            for i in 0..<10 {
                let x = 191 + unit()*182, y = 68 + unit()*36
                c.fill(Path(ellipseIn:CGRect(x:x-30,y:y,width:50 + 14*unit(),height:i%2==0 ? 0.7:1.3)),
                       with: .color(Color(0xFFF8E3).opacity(0.56)))
            }

            func pine(_ x: CGFloat,_ base: CGFloat,_ height: CGFloat, _ color: Color) {
                let r = height * (0.13 + unit()*0.085)
                var p = Path()
                p.move(to: .init(x:x, y:base-height))
                for direction in [1.0,-1.0] {
                    if direction < 0 { p.move(to: .init(x:x,y:base-height)) }
                    for tier in 0..<6 {
                        let n = Double(tier)
                        let dx = direction * r * (0.35 + n*0.16) * (0.74+unit()*0.38)
                        let dy = base - height + height*(0.27 + 0.121*n)
                        p.addLine(to: .init(x:x+dx*0.65,y:dy-height*0.061))
                        p.addLine(to: .init(x:x+dx*1.06,y:dy+height*0.013))
                        p.addLine(to: .init(x:x+dx*0.41,y:dy-height*0.021))
                    }
                    p.addLine(to:.init(x:x,y:base-height*0.10)); p.closeSubpath()
                }
                c.fill(p, with: .color(color))
                c.fill(box(x-height*0.016,base-height*0.48,max(0.4,height*0.032),height*0.52),with:.color(color))
            }
            func ridge(_ ys:[Double], _ dark:Int, _ light:Int, _ bottom:Double, _ trees:Double = 0) {
                let step = w / Double(ys.count-1)
                var outline = Path()
                outline.move(to:.init(x:0, y:ys[0]))
                for i in 0...Int(w) {
                    let x = Double(i)
                    let j = min(Int(x/step),ys.count-2)
                    let t = x/step - Double(j)
                    let y = ys[j]*(1-t) + ys[j+1]*t + sin(x*0.37)*0.43 + sin(x*0.1)*1.1 + (unit()-0.5)*1.4
                    outline.addLine(to:.init(x:x,y:y))
                    if trees > 0, unit() > 0.50 {
                        pine(x,y+1.3, trees*(0.3 + unit()*0.79),Color(dark))
                    }
                }
                outline.addLine(to:.init(x:w,y:bottom)); outline.addLine(to:.init(x:0,y:bottom))
                outline.closeSubpath()
                c.fill(outline, with:.linearGradient(Gradient(colors:[Color(dark),Color(light)]),
                                                     startPoint:.init(x:0,y:ys.min()!+4), endPoint:.init(x:0,y:bottom)))
            }
            ridge([150,146,149,141,152,142,137,122,112,94,103,96,77,88,81,95,91],
                  0xB9CABC,0xFAF2D9,153)
            ridge([158,160,148,155,149,152,139,138,122,118,106,116,104,99,93,84,70],
                  0x84A998,0xE7EAD2,155)
            ridge([157,151,159,152,151,154,149,138,139,132,120,124,114,109,96,87,90],
                  0x588574,0xD7E6CF,154,4)
            ridge([161,159,147,159,161,159,153,150,145,139,141,135,127,123,116,101,104],
                  0x3F7561,0xAAC9AC,154,8)
            c.fill(box(0,151,w,42),with:.linearGradient(Gradient(colors:[Color(0xDFEBD4),Color(0x9AC3B0)]),
                                                        startPoint:.init(x:0,y:152),endPoint:.init(x:0,y:191)))
            for _ in 0..<115 {
                let x = unit()*w, y = 152+unit()*41
                c.fill(box(x,y,unit()*32,0.32+unit()*0.48),
                       with:.color((unit() > 0.5 ? Color.white : Color(0x679B7D)).opacity(0.38)))
            }
            for i in 0..<22 {
                let y = 153 + Double(i)*1.9
                c.fill(box(240+unit()*40,y,3+unit()*26,0.7),with:.color(Color(0xFFF3D1).opacity(0.95)))
            }
            ridge([200,200,199,198,196,195,190,180,162,149,144,135,129,124,118],
                  0x2B6353,0x619580,202,10)
            c.fill(box(0,151,304,55), with:.radialGradient(
                Gradient(colors:[Color(0xC8E6C7).opacity(0.88),Color(0xC8E6C7).opacity(0)]),
                center:.init(x:121,y:178), startRadius:4, endRadius:127))
            ridge([155,162,168,181,182,189,190,193,188,181,181,171,159,154,149,139,137],
                  0x245746,0x326B53,196,11)
            for _ in 0..<64 {
                let x = 272 + unit()*137
                pine(x,197-(x-272)*0.31,12+(x-272)*unit()*0.47, Color(0x194E3D))
            }
            for (x,y,ht) in [(8.0,192.0,59.0),(23,194,46),(39,196,42),(308,203,60),(332,198,58),(359,192,89),(376,191,71),(390,185,115)] {
                pine(x,y,ht,Color(0x124432))
            }
            for (x,y,k) in [(206.0,71.0,0.92),(219,64,0.62),(232,72,0.42)] {
                var bird = Path()
                bird.move(to: .init(x:x - 6*k,y:y-2*k))
                bird.addQuadCurve(to:.init(x:x,y:y+1.5*k),control:.init(x:x-2*k,y:y-2*k))
                bird.addQuadCurve(to:.init(x:x+6*k,y:y-2.5*k),control:.init(x:x+1.8*k,y:y-2*k))
                c.stroke(bird,with:.color(Color(0x416B5C)), style:.init(lineWidth:1.2*k,lineCap:.round))
            }
        }.accessibilityHidden(true)
    }
}

extension ChargePanel {
    var forest: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Hills().clipped()
                VStack(alignment:.leading,spacing: 0) {
                    header
                    percent(53).padding(.top,5)
                    HStack(spacing: 4) {
                        Image(systemName: status?.powerSource == "电池供电" ? "battery.75percent" : "powerplug.fill")
                        Text(stateText).lineLimit(1).minimumScaleFactor(0.82).help(stateHelp)
                    }.font(.system(size:12.5,weight:.medium)).frame(maxWidth: 196, alignment: .leading)
                }.padding(.horizontal,22).padding(.top,18)
            }.frame(height:190)
            VStack(spacing:0) {
                controls
                Spacer(minLength:12)
                hairline
                Spacer(minLength:12)
                thermalTitle
                Spacer(minLength:10)
                HStack(spacing:11) {
                    ForEach(SensorGroup.allCases) { sensor in
                        let col = sensor.tint(theme)
                        Button { detail = sensor } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing:5) {
                                    Image(systemName:sensor.symbol).foregroundStyle(col)
                                    Text(sensor.rawValue)
                                }.font(.system(size:12, weight:.medium)).foregroundStyle(faint)
                                number(sensor,size:22)
                                sparkline(sensor, color: col).frame(height:28)
                            }
                            .padding(11).frame(maxWidth:.infinity)
                            .background(col.opacity(0.07),in:RoundedRectangle(cornerRadius:15))
                        }.help("查看" + sensor.rawValue + "温度趋势")
                    }
                }
                Spacer(minLength:12)
                hairline
                Spacer(minLength:12)
                fans
            }.padding(.horizontal,21).padding(.vertical,18)
        }.frame(width: Self.size.width, height: Self.size.height).background(Color(0xFAFAF4))
    }
}
