import SwiftUI
import AppKit

enum Metrics {
    static let control: CGFloat = 30
    static let row: CGFloat = 32
    static let radius: CGFloat = 6
    static let gap: CGFloat = 8
    static let margin: CGFloat = 16
    static let font: CGFloat = 13
    static let icon: CGFloat = 15
}
extension Color {
    private static func adaptive(_ light: CGFloat,_ dark: CGFloat) -> Color {
        Color(nsColor:NSColor(name:nil) { appearance in
            NSColor(white:appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark : light,alpha:1)
        })
    }
    static var laneBackground: Color { adaptive(1,24.0/255) }
    static var laneSidebar: Color { adaptive(247.0/255,32.0/255) }
    static var laneBorder: Color { adaptive(222.0/255,56.0/255) }
    static var laneSurface: Color { laneBackground }
    static var laneSelected: Color { adaptive(234.0/255,52.0/255) }
}
struct LaneFrame: ViewModifier {
    var focused = false
    var selected = false
    func body(content: Content) -> some View {
        content.background(selected ? Color.laneSelected : Color.laneSurface,in:RoundedRectangle(cornerRadius:Metrics.radius))
            .overlay(RoundedRectangle(cornerRadius:Metrics.radius).strokeBorder(focused ? Color.primary.opacity(0.4) : .laneBorder,lineWidth:1))
    }
}
struct LaneButtonStyle: ButtonStyle {
    var fullWidth = false
    @Environment(\.isEnabled) private var enabled
    init(fullWidth:Bool = false) { self.fullWidth=fullWidth }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:Metrics.font,weight:.medium))
            .foregroundStyle(Color.primary)
            .padding(.horizontal,10).frame(height:Metrics.control)
            .frame(maxWidth:fullWidth ? .infinity : nil)
            .modifier(LaneFrame(selected:configuration.isPressed))
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}
struct LaneIcon: View {
    @Environment(\.isEnabled) private var enabled
    let symbol: String
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:Metrics.icon)).frame(width:Metrics.control,height:Metrics.control)
                .modifier(LaneFrame())
        }.buttonStyle(.plain).opacity(enabled ? 1 : 0.45).help(help).accessibilityLabel(help)
    }
}
struct LaneField: View {
    let title: String
    @Binding var text: String
    var symbol: String? = nil
    @FocusState.Binding var focused: Bool
    var body: some View {
        HStack(spacing:Metrics.gap) {
            if let symbol { Image(systemName:symbol).font(.system(size:Metrics.icon)).foregroundStyle(.secondary) }
            TextField(title,text:$text).textFieldStyle(.plain).font(.system(size:Metrics.font)).focused($focused)
        }.padding(.horizontal,10).frame(height:Metrics.control).modifier(LaneFrame(focused:focused))
    }
}
struct LaneMenu<Content: View>: View {
    let title: String
    var width: CGFloat? = nil
    var fullWidth: Bool = false
    let content: () -> Content
    @State private var expanded = false
    @Environment(\.isEnabled) private var enabled
    init(title:String,width:CGFloat? = nil,fullWidth:Bool = false,@ViewBuilder content:@escaping () -> Content) { self.title=title; self.width=width; self.fullWidth=fullWidth; self.content=content }
    var body: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing:Metrics.gap) {
                Text(title).lineLimit(1)
                Spacer(minLength:4)
                Image(systemName:"chevron.down").font(.system(size:10,weight:.medium))
            }.font(.system(size:Metrics.font)).padding(.horizontal,10)
                .frame(height:Metrics.control).frame(width:width)
                .frame(maxWidth:fullWidth ? .infinity : nil)
                .modifier(LaneFrame(selected:expanded))
        }.buttonStyle(.plain).opacity(enabled ? 1 : 0.45)
            .fixedSize(horizontal:width == nil && !fullWidth,vertical:true)
            .accessibilityLabel(title).accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .popover(isPresented:$expanded,arrowEdge:.bottom) {
                VStack(alignment:.leading,spacing:4) { content() }
                    .buttonStyle(LaneMenuOptionStyle(dismiss:{expanded=false}))
                    .padding(8).frame(minWidth:width ?? 160,maxWidth:360)
                    .background(Color.laneBackground)
            }
    }
}
private struct LaneMenuOptionStyle: PrimitiveButtonStyle {
    let dismiss: () -> Void
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.trigger(); dismiss() } label: {
            configuration.label
            .foregroundStyle(Color.primary)
            .frame(maxWidth:.infinity,alignment:.leading)
            .padding(.horizontal,8).frame(minHeight:Metrics.control)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct LaneSegments: View {
    @Binding var selection: String
    let options: [(String,String)]
    var body: some View {
        HStack(spacing:0) {
            ForEach(options.indices,id:\.self) { index in
                let option = options[index]
                Button { selection = option.1 } label: {
                    Text(option.0).font(.system(size:Metrics.font,weight:selection == option.1 ? .semibold : .regular))
                        .frame(maxWidth:.infinity).frame(height:Metrics.control-4)
                        .background(selection == option.1 ? Color.laneSelected : .clear,in:RoundedRectangle(cornerRadius:4))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(selection == option.1 ? .isSelected : [])
            }
        }.padding(2).modifier(LaneFrame())
    }
}
struct LaneNavRow: View {
    let title: String
    let symbol: String
    let selected: Bool
    var count: Int? = nil
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            HStack(spacing:Metrics.gap) {
                Image(systemName:symbol).font(.system(size:Metrics.icon)).frame(width:19)
                Text(title).font(.system(size:Metrics.font,weight:selected ? .semibold : .regular))
                Spacer(minLength:0)
                if let count, count > 0 { Text("\(count)").font(.system(size:11)).foregroundStyle(.secondary) }
            }.padding(.horizontal,8).frame(height:Metrics.row)
                .background(selected ? Color.laneSelected : .clear,in:RoundedRectangle(cornerRadius:Metrics.radius))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
struct LaneEmpty: View {
    let title: String
    var subtitle: String = ""
    var symbol: String = "shippingbox"
    var body: some View {
        VStack(spacing:Metrics.gap) {
            Image(systemName:symbol).font(.system(size:26)).foregroundStyle(.secondary)
            Text(title).font(.system(size:13,weight:.medium))
            if !subtitle.isEmpty { Text(subtitle).font(.system(size:13)).foregroundStyle(.secondary).multilineTextAlignment(.center) }
        }.padding(Metrics.margin).frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
struct LaneToggle: View {
    let title: String
    @Binding var value: Bool
    var body: some View {
        HStack {
            Text(title); Spacer()
            Button { value.toggle() } label: {
                ZStack(alignment:value ? .trailing : .leading) {
                    Capsule().fill(value ? Color.primary.opacity(0.70) : Color.primary.opacity(0.12))
                    Circle().fill(Color.laneBackground).frame(width:14,height:14).padding(3)
                }.frame(width:34,height:20).frame(height:Metrics.control)
            }.buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(value ? "On" : "Off")
        }.frame(minHeight:Metrics.row)
    }
}
struct LaneSection<Content: View>: View {
    let title: String
    let content: () -> Content
    init(title:String,@ViewBuilder content:@escaping () -> Content) { self.title=title; self.content=content }
    var body: some View {
        VStack(alignment:.leading,spacing:Metrics.gap) {
            if !title.isEmpty { Text(title).font(.system(size:13,weight:.semibold)) }
            VStack(alignment:.leading,spacing:Metrics.gap) { content() }
                .padding(12).frame(maxWidth:.infinity,alignment:.leading).modifier(LaneFrame())
        }
    }
}
