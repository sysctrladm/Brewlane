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
    static let compactHorizontalPadding: CGFloat = 8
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
    var horizontalPadding: CGFloat = 10
    @Environment(\.isEnabled) private var enabled
    init(fullWidth:Bool = false,horizontalPadding:CGFloat = 10) { self.fullWidth=fullWidth; self.horizontalPadding=horizontalPadding }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:Metrics.font,weight:.medium))
            .foregroundStyle(Color.primary)
            .padding(.horizontal,horizontalPadding).frame(height:Metrics.control)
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
// Shared flat dropdown. The child panel uses public AppKit APIs instead of a
// popover (which always supplies its own arrow and appearance).
@MainActor struct LaneMenuItem {
    let title: String
    var selected = false
    var enabled = true
    var destructive = false
    var action: (() -> Void)?

    init(_ title: String, selected: Bool = false, enabled: Bool = true, destructive: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.selected = selected; self.enabled = enabled; self.destructive = destructive; self.action = action
    }
    private init() { title = ""; action = nil }
    static var divider: LaneMenuItem { LaneMenuItem() }
}

@MainActor struct LaneMenu: View {
    let title: String
    var width: CGFloat? = nil
    var fullWidth = false
    let confirmation: String?
    let horizontalPadding: CGFloat
    let iconOnly: Bool
    let minimumPopupWidth: CGFloat?
    let items: [LaneMenuItem]
    @State private var expanded = false
    @Environment(\.isEnabled) private var enabled
    init(title:String,width:CGFloat? = nil,fullWidth:Bool = false,confirmation:String? = nil,horizontalPadding:CGFloat = 10,iconOnly:Bool = false,minimumPopupWidth:CGFloat? = nil,items:[LaneMenuItem]) {
        self.title = title; self.width = width; self.fullWidth = fullWidth; self.confirmation = confirmation; self.horizontalPadding = horizontalPadding; self.iconOnly = iconOnly; self.minimumPopupWidth = minimumPopupWidth; self.items = items
    }
    private var menuAccessibilityValue: String {
        let state = expanded ? "Expanded" : "Collapsed"
        return confirmation.map { $0 + ", " + state } ?? state
    }
    var body: some View {
        Button { expanded.toggle() } label: {
            if iconOnly {
                Image(systemName:"ellipsis").font(.system(size:Metrics.icon,weight:.medium))
                    .frame(width:Metrics.control,height:Metrics.control)
                    .modifier(LaneFrame())
                    .contentShape(Rectangle())
            } else {
                HStack(spacing:Metrics.gap) {
                    Text(title).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength:4)
                    if let confirmation {
                        Image(systemName:"checkmark.circle")
                            .font(.system(size:13)).foregroundStyle(.secondary)
                            .help(confirmation).accessibilityHidden(true)
                    }
                    Image(systemName:"chevron.down").font(.system(size:10,weight:.medium))
                }.font(.system(size:Metrics.font)).padding(.horizontal,horizontalPadding)
                    .frame(height:Metrics.control).frame(width:width)
                    .frame(maxWidth:fullWidth ? .infinity : nil)
                    .modifier(LaneFrame())
            }
        }.buttonStyle(.plain).opacity(enabled ? 1 : 0.45)
            .fixedSize(horizontal:iconOnly || (width == nil && !fullWidth),vertical:true)
            .accessibilityLabel(title).accessibilityValue(menuAccessibilityValue)
            .background(LaneMenuAnchor(expanded:$expanded,enabled:enabled,minimumPopupWidth:minimumPopupWidth,items:items))
            .onChange(of:enabled) { _,value in if !value { expanded = false } }
            .onDisappear { expanded = false }
    }
}

@MainActor private struct FlatMenuContents: View {
    let items: [LaneMenuItem]
    let keyboardIndex: Int?
    let choose: (Int) -> Void
    var body: some View {
        ScrollView {
            VStack(spacing:2) {
                ForEach(items.indices,id:\.self) { i in
                    let item = items[i]
                    if item.action == nil {
                        Divider().frame(height:1)
                    } else {
                        FlatMenuRow(item:item,keyboardFocused:keyboardIndex == i) { choose(i) }
                    }
                }
            }.padding(4)
        }.scrollIndicators(.hidden)
            .background(Color.laneBackground)
            .clipShape(RoundedRectangle(cornerRadius:Metrics.radius))
            .overlay(RoundedRectangle(cornerRadius:Metrics.radius).strokeBorder(Color.laneBorder,lineWidth:1))
    }
}

@MainActor private struct FlatMenuRow: View {
    let item: LaneMenuItem
    let keyboardFocused: Bool
    let action: () -> Void
    @State private var hovered = false
    init(item:LaneMenuItem,keyboardFocused:Bool,action:@escaping () -> Void) {
        self.item = item; self.keyboardFocused = keyboardFocused; self.action = action
    }
    var body: some View {
        Button(role:item.destructive ? .destructive : nil,action:action) {
            Text(item.title).font(.system(size:Metrics.font))
                .foregroundStyle(Color.primary).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth:.infinity,alignment:.leading)
                .padding(.horizontal,8).frame(height:Metrics.control)
                .background(item.selected || hovered || keyboardFocused ? Color.laneSelected : .clear,
                            in:RoundedRectangle(cornerRadius:4))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!item.enabled)
            .opacity(item.enabled ? 1 : 0.45)
            .onHover { hovered = $0 && item.enabled }
            .help(item.title)
            .accessibilityAddTraits(item.selected ? .isSelected : [])
    }
}

private final class FlatMenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor private struct LaneMenuAnchor: NSViewRepresentable {
    @Binding var expanded: Bool
    let enabled: Bool
    let minimumPopupWidth: CGFloat?
    let items: [LaneMenuItem]
    func makeNSView(context: Context) -> NSView { NSView(frame:.zero) }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func updateNSView(_ view: NSView, context: Context) {
        let c = context.coordinator
        c.expanded = $expanded
        c.items = items
        c.enabled = enabled
        c.minimumPopupWidth = minimumPopupWidth
        if expanded && enabled && !items.isEmpty {
            // Defer window creation until the SwiftUI layout pass has completed.
            if c.panel == nil {
                DispatchQueue.main.async { [weak c, weak view] in
                    guard let c, let view, c.expanded?.wrappedValue == true, c.enabled, c.panel == nil else { return }
                    c.show(from:view)
                }
            } else { c.refreshContents() }
        } else { c.dismiss(updateBinding:false) }
    }
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.expanded = nil
        coordinator.dismiss(updateBinding:false)
    }

    @MainActor final class Coordinator: NSObject {
        var expanded: Binding<Bool>?
        var items: [LaneMenuItem] = []
        var enabled = true
        var minimumPopupWidth: CGFloat?
        fileprivate var panel: FlatMenuPanel?
        private weak var anchor: NSView?
        private weak var parent: NSWindow?
        private var monitor: Any?
        private var keyboardIndex: Int?

        private func contents() -> FlatMenuContents {
            FlatMenuContents(items:items,keyboardIndex:keyboardIndex) { [weak self] in self?.choose($0) }
        }
        func refreshContents() {
            if let i = keyboardIndex, !items.indices.contains(i) { keyboardIndex = nil }
            if let host = panel?.contentView as? NSHostingView<FlatMenuContents> { host.rootView = contents() }
        }
        func show(from view: NSView) {
            guard let window = view.window, view.bounds.width > 0,
                  let screen = window.screen ?? NSScreen.main else {
                expanded?.wrappedValue = false; return
            }
            let trigger = window.convertToScreen(view.convert(view.bounds,to:nil))
            let visible = screen.visibleFrame
            let width = min(max(trigger.width,minimumPopupWidth ?? trigger.width),visible.width)
            let rowHeight = items.reduce(CGFloat(8)) { $0 + ($1.action == nil ? 1 : Metrics.control) }
            let desired = rowHeight + CGFloat(max(0,items.count-1))*2 + 2
            let below = max(0,trigger.minY-visible.minY-4)
            let above = max(0,visible.maxY-trigger.maxY-4)
            let openBelow = below >= desired || below >= above
            let height = min(desired,openBelow ? below : above)
            guard height >= Metrics.control else { expanded?.wrappedValue = false; return }
            let alignedX = minimumPopupWidth == nil ? trigger.minX : trigger.maxX-width
            let x = min(max(alignedX,visible.minX),visible.maxX-width)
            let y = openBelow ? trigger.minY-height-4 : trigger.maxY+4
            let rect = NSRect(x:x,y:y,width:width,height:height)
            let popup = FlatMenuPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            popup.isReleasedWhenClosed = false
            popup.backgroundColor = .clear
            popup.isOpaque = false
            popup.hasShadow = true
            popup.appearance = window.effectiveAppearance
            popup.contentView = NSHostingView(rootView:contents())
            popup.setFrame(rect,display:false)
            anchor = view; parent = window; panel = popup
            window.addChildWindow(popup,ordered:.above)
            let mask: NSEvent.EventTypeMask = [.leftMouseDown,.rightMouseDown,.otherMouseDown,.keyDown,.scrollWheel]
            monitor = NSEvent.addLocalMonitorForEvents(matching:mask) { [weak self] event in
                guard let self else { return event }; return self.handle(event)
            }
            let center = NotificationCenter.default
            center.addObserver(self,selector:#selector(parentChanged(_:)),name:NSWindow.willCloseNotification,object:window)
            center.addObserver(self,selector:#selector(parentChanged(_:)),name:NSWindow.didMoveNotification,object:window)
            center.addObserver(self,selector:#selector(parentChanged(_:)),name:NSWindow.didResizeNotification,object:window)
            center.addObserver(self,selector:#selector(parentChanged(_:)),name:NSWindow.didMiniaturizeNotification,object:window)
            center.addObserver(self,selector:#selector(parentChanged(_:)),name:NSApplication.didResignActiveNotification,object:nil)
            popup.makeKeyAndOrderFront(nil)
        }
        @objc private func parentChanged(_ notification: Notification) {
            dismiss(restoreFocus:notification.name != NSApplication.didResignActiveNotification && notification.name != NSWindow.willCloseNotification && notification.name != NSWindow.didMiniaturizeNotification)
        }

        private func handle(_ event: NSEvent) -> NSEvent? {
            guard let popup = panel else { return event }
            if event.type == .keyDown {
                if event.modifierFlags.contains(.command) { dismiss(); return event }
                switch event.keyCode {
                case 53: dismiss(); return nil // Escape
                case 125,126:
                    let eligible = items.indices.filter { items[$0].action != nil && items[$0].enabled }
                    if !eligible.isEmpty {
                        let current = keyboardIndex.flatMap { eligible.firstIndex(of:$0) }
                        let next = current.map { min(max($0 + (event.keyCode == 125 ? 1 : -1),0),eligible.count-1) }
                            ?? (event.keyCode == 125 ? 0 : eligible.count-1)
                        keyboardIndex = eligible[next]; refreshContents()
                    }
                    return nil
                case 36,76,49: // Return, keypad Enter, Space
                    if let i = keyboardIndex ?? items.indices.first(where:{items[$0].selected && items[$0].enabled}) { choose(i); return nil }
                    if let i = items.indices.first(where:{items[$0].action != nil && items[$0].enabled}) { choose(i); return nil }
                    return nil
                default:
                    if event.keyCode == 48 { dismiss(); return event } // Tab returns to normal navigation
                    return event
                }
            }
            if event.window === popup { return event }
            // Clicking the trigger closes the dropdown without toggling it open again.
            let onTrigger = event.type == .leftMouseDown && event.window === parent
                && (anchor.map { $0.bounds.contains($0.convert(event.locationInWindow,from:nil)) } ?? false)
            dismiss()
            return onTrigger ? nil : event
        }
        private func choose(_ i: Int) {
            guard items.indices.contains(i), items[i].enabled, let action = items[i].action else { return }
            dismiss()
            action()
        }
        func dismiss(updateBinding: Bool = true, restoreFocus: Bool = true) {
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            NotificationCenter.default.removeObserver(self)
            if let popup = panel {
                let restoreKey = restoreFocus && popup.isKeyWindow && NSApp.isActive
                parent?.removeChildWindow(popup)
                popup.orderOut(nil); popup.contentView = nil; panel = nil
                if restoreKey, parent?.isVisible == true { parent?.makeKey() }
            }
            anchor = nil; parent = nil; keyboardIndex = nil
            if updateBinding { expanded?.wrappedValue = false }
        }
    }
}
struct LaneSegments: View {
    @Binding var selection: String
    let options: [(String,String)]
    private let horizontalPadding: CGFloat = 14
    private let inset: CGFloat = 2
    private let selectedRadius: CGFloat = 4

    var body: some View {
        HStack(spacing:0) {
            ForEach(options.indices,id:\.self) { index in
                let option = options[index]
                let isSelected = selection == option.1
                Button { selection = option.1 } label: {
                    // The invisible semibold label reserves the same natural
                    // width in both states; the visible overlay cannot resize it.
                    Text(option.0).font(.system(size:Metrics.font,weight:.semibold))
                        .fixedSize()
                        .hidden()
                        .accessibilityHidden(true)
                        .overlay {
                            Text(option.0).font(.system(size:Metrics.font,weight:isSelected ? .semibold : .medium))
                                .fixedSize()
                        }
                        .padding(.horizontal,horizontalPadding)
                        .frame(height:Metrics.control - 2 * inset)
                        .background(isSelected ? Color.laneSelected : .clear,in:RoundedRectangle(cornerRadius:selectedRadius))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(option.0)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(inset)
        .frame(height:Metrics.control)
        .modifier(LaneFrame())
        .fixedSize(horizontal:true,vertical:false)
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
