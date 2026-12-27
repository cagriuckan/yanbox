import SwiftUI
import YanboxCore

enum LimitStyle: String {
    case progress, rings
    var alternate: Self { self == .progress ? .rings : .progress }
    var symbol: String { self == .rings ? "circle.circle" : "chart.bar.fill" }
    var label: String { self == .rings ? L("Two rings", "Çift halka") : L("Progress bars", "Yatay çubuklar") }
}

extension ClaudeSource {
    var label: String {
        switch self {
        case .automatic: L("Automatic", "Otomatik")
        case .app: L("Claude app", "Claude uygulaması")
        case .terminal: "Terminal"
        }
    }
    var symbol: String { self == .automatic ? "arrow.triangle.branch" : self == .app ? "macwindow" : "terminal" }
}

/// Keep time labels short even when the system uses long unit names.
func shortInterval(_ seconds: TimeInterval) -> String {
    let minutes = max(0, Int(seconds / 60))
    if minutes >= 1440 { return "\(minutes / 1440)" + L("d ", "g ") + "\(minutes / 60 % 24)" + L("h", "sa") }
    if minutes >= 60 { return "\(minutes / 60)" + L("h ", "sa ") + "\(minutes % 60)" + L("m", "dk") }
    if minutes > 0 { return "\(minutes)" + L("m", "dk") }
    return "<1" + L("m", "dk")
}

struct LimitView: View {
    let model: DashboardModel
    let filter: ProviderFilter
    let style: LimitStyle
    let source: ClaudeSource

    var body: some View {
        let claude = model.claudeLimits[source] ?? ClaudeLimits(quotas: [], measured: nil)
        GeometryReader { geo in
            let horizontal = geo.size.width >= 500 && geo.size.width > geo.size.height * 1.7
            let stacked = !horizontal && filter == .all
            let emptyHeight = min(48, geo.size.height * 0.28)
            let layout = horizontal ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 8))
            layout {
                if filter != .claude {
                    ProviderLimits(name: "Codex", quotas: model.quotas, measured: model.measured, style: style)
                        .frame(height: stacked && model.quotas.isEmpty && !claude.quotas.isEmpty ? emptyHeight : nil)
                }
                if filter == .all {
                    Rectangle().fill(.white.opacity(0.1))
                        .frame(width: horizontal ? 1 : nil, height: horizontal ? nil : 1)
                }
                if filter != .codex {
                    ProviderLimits(name: "Claude Code", quotas: claude.quotas, measured: claude.measured, style: style, snapshot: claude.desktopSnapshot, source: source)
                        .frame(height: stacked && claude.quotas.isEmpty && !model.quotas.isEmpty ? emptyHeight : nil)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

private struct ProviderLimits: View {
    let name: String
    let quotas: [Quota]
    let measured: Date?
    let style: LimitStyle
    var snapshot = false
    var source = ClaudeSource.automatic

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 87
            let logo: CGFloat = compact ? 15 : geo.size.height > 140 ? 23 : 18
            VStack(alignment: .leading, spacing: compact ? 3 : 7) {
                HStack(spacing: 6) {
                    ProviderLogo(name: name, size: logo)
                    Text(name).font(.system(size: logo * 0.85, weight: .semibold))
                    Spacer(minLength: 0)
                    if quotas.isEmpty && geo.size.height < 41 {
                        Text(L("Awaiting data", "Veri bekleniyor")).font(.caption).foregroundStyle(.secondary)
                    } else if let measured, geo.size.width > 184 {
                        if (snapshot || source != .automatic) && !quotas.isEmpty {
                            TimelineView(.everyMinute) { time in
                                Text((source == .automatic ? L("Cached", "Kayıt") : source.label) + " · " + shortInterval(time.date.timeIntervalSince(measured)))
                                    .font(.caption).foregroundStyle(.secondary)
                            }.help((snapshot ? L("Claude Desktop · ", "Claude masaüstü · ") : L("Terminal · ", "Terminal · ")) + measured.formatted())
                        } else {
                            Text(measured, style: .time).font(.caption).foregroundStyle(.secondary)
                                .help(L("Last update", "Son ölçüm"))
                        }
                    }
                }.frame(height: logo)
                if quotas.isEmpty && geo.size.height >= 41 {
                    Label(source == .terminal ? L("Use Claude in the terminal", "Terminalde Claude kullan")
                          : L("Waiting for usage data", "Limit verisi bekleniyor"), systemImage: source == .terminal ? "terminal" : "clock")
                        .foregroundStyle(.secondary).font(.callout)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !quotas.isEmpty {
                    let layout = style == .rings ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 3))
                    layout {
                        ForEach(quotas) { quota in
                            LimitGauge(quota: quota, style: style)
                        }
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }
}

private struct LimitGauge: View {
    let quota: Quota
    let style: LimitStyle
    private var tint: Color {
        if quota.expired { return .secondary }
        if quota.remaining <= 0.1 { return .red }
        if quota.remaining <= 0.2 { return .orange }
        return quota.minutes >= 1440 ? .mint : .cyan
    }
    private var period: String {
        if quota.minutes == 10080 { return L("Weekly", "Haftalık") }
        if quota.minutes % 60 == 0 { return "\(quota.minutes / 60)" + L(" hours", " saat") }
        return "\(quota.minutes) min"
    }
    private var percent: String { quota.expired ? "–" : quota.remaining.formatted(.percent.precision(.fractionLength(0)).locale(appLocale)) }
    @ViewBuilder private var reset: some View {
        if let date = quota.reset {
            HStack(spacing: 3) {
                Image(systemName: "arrow.clockwise").font(.system(size: 10))
                TimelineView(.everyMinute) { time in
                    Text(shortInterval(date.timeIntervalSince(time.date))).monospacedDigit()
                }
            }.foregroundStyle(.secondary).font(.system(size: 12))
        } else if quota.expired {
            Text(L("Not updated", "Güncel değil")).foregroundStyle(.secondary).font(.system(size: 12))
        }
    }

    private var hint: String {
        if quota.expired {
            return period + L(" · This window has reset since the last reading", " · Son ölçümden beri bu süre yenilendi")
        }
        let title = period + " · " + percent + L(" remaining", " kaldı")
        guard let date = quota.reset else {
            return title + L(" · Desktop snapshot, reset unknown", " · Masaüstü kaydı, yenilenme bilinmiyor")
        }
        return title + L(" · Resets ", " · Yenilenme ") + date.formatted()
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            Group {
                if style == .rings {
                    let tall = h >= 112 && w >= 84
                    let diameter = max(0, min(164, tall ? min(w, h - 44) : min(w * 0.5, h)))
                    let layout = tall ? AnyLayout(VStackLayout(spacing: 7)) : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        ring(diameter)
                        VStack(alignment: tall ? .center : .leading, spacing: 3) {
                            Text(period).font(.system(size: tall ? 15 : 13, weight: .medium))
                            if h >= 34 { reset }
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if h >= 44 {
                    VStack(spacing: 6) {
                        HStack {
                            Text(period).font(.system(size: h >= 64 ? 16 : 13, weight: .medium))
                            reset
                            Spacer(minLength: 0)
                            value(h >= 64 ? 22 : 16)
                        }
                        bar.frame(height: min(12, h * 0.15))
                    }.frame(maxHeight: .infinity)
                } else {
                    HStack(spacing: 6) {
                        Text(period).frame(width: 47, alignment: .leading)
                        bar.frame(height: max(3, min(8, h * 0.3)))
                        value(14).frame(width: 42, alignment: .trailing)
                        if w > 216, quota.reset != nil { reset.frame(width: 73, alignment: .trailing) }
                    }.font(.system(size: 13)).frame(maxHeight: .infinity)
                }
            }.frame(width: w, height: h)
        }
        .help(hint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quota.expired ? hint : period + " · " + percent + L(" remaining", " kaldı"))
    }

    private func value(_ size: CGFloat) -> some View {
        Text(percent).font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit().foregroundStyle(tint)
    }
    private func ring(_ size: CGFloat) -> some View {
        let line = max(2, size * 0.085)
        return ZStack {
            Circle().stroke(.white.opacity(0.10), lineWidth: line)
            Circle().trim(from: 0, to: quota.remaining)
                .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            value(max(10, size * 0.235)).frame(width: size * 0.72)
        }.padding(line / 2).frame(width: size, height: size)
    }
    private var bar: some View {
        GeometryReader { geo in
            Capsule().fill(.white.opacity(0.1)).overlay(alignment: .leading) {
                Capsule().fill(tint).frame(width: geo.size.width * quota.remaining)
            }
        }
    }
}
