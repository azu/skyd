import AppKit
import SwiftUI

struct Display {
    var title: String
    var symbol: String
    var color: NSColor
    var detail: String
    var seconds: Int?
    var border = true
    var showSeconds = true
    var visibleSeconds: Int? { showSeconds ? seconds : nil }

    static func make(_ r: Report, wake: Bool, issue: String?, limit: Int = Countdown.defaultSeconds, starting: Bool = false,
                     showSeconds: Bool = true, wakeBorder: Bool = true, stopPhrase: String = WakePhrase.defaultStop) -> Self {
        let orange = NSColor(srgbRed: 1, green: 0.68, blue: 0.24, alpha: 1)
        let voiceDetail = wake ? localized("音声 ON   /   %@", stopPhrase) : localized("SKYDIVE   /   音声 ON")
        if let warning = r.error ?? (r.sample.phase.voice == true ? nil : issue) {
            return Self(title: localized("要確認"), symbol: "exclamationmark.triangle.fill", color: orange, detail: warning)
        }
        if starting {
            return Self(title: localized("起動中"), symbol: "ellipsis.circle.fill", color: .systemCyan, detail: localized("SKYDIVE   /   準備中"))
        }
        switch r.sample.phase {
        case .listening:
            return Self(title: localized("受付中"), symbol: "mic.fill", color: .init(srgbRed: 0.25, green: 1, blue: 0.68, alpha: 1),
                        detail: issue ?? voiceDetail, seconds: r.remaining, showSeconds: showSeconds)
        case .working:
            return Self(title: localized("処理中"), symbol: "waveform", color: .systemCyan, detail: issue ?? voiceDetail, seconds: limit)
        case .unverified, .unknown:
            return Self(title: r.sample.phase == .unknown ? localized("確認不能") : localized("停止保留"), symbol: "questionmark.circle.fill",
                        color: orange, detail: r.sample.note)
        case .taskOnly, .closed, .off:
            let detail = r.sample.phase == .taskOnly ? localized("タスク継続") : (r.sample.phase == .closed ? localized("未起動") : localized("停止中"))
            return Self(title: wake ? localized("合言葉待ち") : localized("音声 OFF"), symbol: wake ? "ear" : "mic.slash.fill",
                        color: wake ? .systemPurple : .lightGray, detail: "SKYDIVE   /   " + detail, border: wake && wakeBorder)
        }
    }
}

private struct StatusIcon: View {
    let status: Display

    var body: some View {
        Image(systemName: status.symbol)
            .font(.system(size: 24, weight: .semibold))
            .foregroundStyle(Color(nsColor: status.color))
            .frame(width: 48, height: 48)
            .background(Color(red: 0.042, green: 0.065, blue: 0.096).opacity(0.96), in: Circle())
            .accessibilityLabel(status.title)
            .accessibilityValue(status.detail)
    }
}

private struct Badge: View {
    let status: Display
    var body: some View {
        let tint = Color(nsColor: status.color)
        HStack(spacing: 15) {
            Image(systemName: status.symbol).font(.system(size: 36, weight: .bold))
                .foregroundStyle(tint).frame(width: 64, height: 64)
                .background(tint.opacity(0.13), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(status.detail).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.6)
                HStack(alignment: .firstTextBaseline) {
                    Text(status.title).font(.system(size: 36, weight: .heavy)).lineLimit(1)
                    Spacer(minLength: 4)
                    if let seconds = status.visibleSeconds {
                        Text("\(seconds)s").font(.system(size: 32, weight: .bold, design: .rounded))
                            .monospacedDigit().foregroundStyle(tint).lineLimit(1)
                    }
                }.minimumScaleFactor(0.6)
            }
        }
        .padding(.horizontal, 18).frame(width: 342, height: 104)
        .foregroundStyle(.white)
        .background(Color(red: 0.042, green: 0.065, blue: 0.096).opacity(0.96), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(tint.opacity(0.55), lineWidth: 2))
    }
}

enum ScreenBorder {
    static func progress(seconds: Int?, limit: Int) -> CGFloat {
        guard let seconds else { return 0 }
        return max(0, 1 - CGFloat(seconds) / CGFloat(limit))
    }

    static func path(in box: CGRect) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: box.midX, y: box.maxY))
        for point in [CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.maxX, y: box.minY),
                      CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.minX, y: box.maxY)] {
            path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

enum CardCorner: String, CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight

    var title: String {
        switch self {
        case .topLeft: return localized("左上")
        case .topRight: return localized("右上")
        case .bottomLeft: return localized("左下")
        case .bottomRight: return localized("右下")
        }
    }

    static func current(_ defaults: UserDefaults) -> Self {
        defaults.string(forKey: "cardCorner").flatMap(Self.init(rawValue:))
            ?? .topRight
    }

    func frame(in visible: CGRect, size: CGSize) -> CGRect {
        let left = self == .topLeft || self == .bottomLeft
        let bottom = self == .bottomLeft || self == .bottomRight
        return CGRect(x: left ? visible.minX + 24 : visible.maxX - size.width - 24,
                      y: bottom ? visible.minY + 24 : visible.maxY - size.height - 24,
                      width: size.width, height: size.height)
    }
}

final class Overlay {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private let track = CAShapeLayer()
    private let line = CAShapeLayer()
    private let root = NSView()
    private var badge: NSHostingView<AnyView>?
    private var lastDeadline: TimeInterval?

    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        root.wantsLayer = true
        panel.contentView = root
        for layer in [track, line] {
            layer.fillColor = nil
            layer.lineJoin = .round
            layer.lineCap = .round
            root.layer?.addSublayer(layer)
        }
    }

    func draw(_ status: Display, deadline: TimeInterval?, limit: Int, large: Bool, corner: CardCorner, edges: Bool, style: CornerStyle) {
        guard let screen = NSScreen.screens.first else { return }
        let frame = screen.frame
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        badge?.isHidden = style == .hidden
        if style != .hidden {
            let scale: CGFloat = large ? 1.4 : 1
            let base = style == .icon ? CGSize(width: 48, height: 48) : CGSize(width: 342, height: 104)
            let size = CGSize(width: base.width * scale, height: base.height * scale)
            let content = style == .icon ? AnyView(StatusIcon(status: status)) : AnyView(Badge(status: status))
            let view = AnyView(content.scaleEffect(scale).frame(width: size.width, height: size.height))
            if let badge {
                badge.rootView = view
            } else {
                let host = NSHostingView(rootView: view)
                host.sizingOptions = []
                root.addSubview(host)
                badge = host
            }
            let visible = screen.visibleFrame.offsetBy(dx: -frame.minX, dy: -frame.minY)
            badge?.frame = corner.frame(in: visible, size: size)
        }
        let width: CGFloat = large ? 12 : 8
        let box = root.bounds.insetBy(dx: width / 2, dy: width / 2)
        let path = ScreenBorder.path(in: box)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in [track, line] {
            layer.frame = root.bounds
            layer.path = path
            layer.lineWidth = width
            layer.isHidden = !edges || !status.border
            layer.strokeColor = status.color.withAlphaComponent(layer === track ? 0.32 : 0.92).cgColor
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if lastDeadline != deadline || reduceMotion {
            line.removeAnimation(forKey: "countdown")
            lastDeadline = deadline
            let duration = (deadline ?? 0) - ProcessInfo.processInfo.systemUptime
            line.strokeStart = deadline == nil ? 0 : 1
            if reduceMotion {
                line.strokeStart = ScreenBorder.progress(seconds: status.seconds, limit: limit)
                lastDeadline = nil
            } else if duration > 0 {
                let anim = CABasicAnimation(keyPath: "strokeStart")
                anim.fromValue = max(0, 1 - duration / Double(limit))
                anim.toValue = 1
                anim.duration = duration
                anim.timingFunction = CAMediaTimingFunction(name: .linear)
                line.add(anim, forKey: "countdown")
            }
        }
        CATransaction.commit()
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}
