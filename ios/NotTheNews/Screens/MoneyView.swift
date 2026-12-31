import SwiftUI

/// "The bill nobody mails you": debt, interest, who it's owed to, dollars by state.
struct MoneyView: View {
    @Environment(FeedStore.self) private var store
    @Environment(UserStore.self) private var user

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text("Straight from Treasury’s Fiscal Data and USAspending. The live figure is an estimate between Treasury’s daily reports.")
                    .font(.subheadline).foregroundStyle(Theme.mute)
                if let d = store.feed.debt {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Total public debt, estimated now").font(.caption).foregroundStyle(Theme.dim)
                        DebtTicker(debt: d, size: 34)
                        Sparkline(values: store.feed.last30 ?? []).frame(height: 54)
                        Text("Treasury’s last official figure: \(Money.big(d.tot)) on \(Day.short(d.date)).").font(.caption).foregroundStyle(Theme.dim)
                    }.card()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                        StatTile(label: "Added in the last 12 months", value: Money.big(d.tot - d.yrAgo), note: "About \(Money.big((d.tot - d.yrAgo) / 365)) a day")
                        StatTile(label: "Per person", value: Money.whole(d.tot / 342e6), note: "Using about 342 million U.S. residents")
                        if let i = store.feed.int {
                            StatTile(label: "Interest on public debt\(i.fy.map { ", fiscal \($0)" } ?? "")", value: Money.big(i.pub), note: "About \(Money.big(i.pub / 365)) a day")
                        }
                        StatTile(label: "Social Security retirement fund runs dry", value: "Late 2032", note: "Then taxes cover about 78% of scheduled benefits unless Congress acts (2026 Trustees)")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Who the debt is owed to").font(.headline)
                        GeometryReader { g in
                            HStack(spacing: 0) {
                                Rectangle().fill(Theme.accent).frame(width: g.size.width * d.pub / d.tot)
                                Rectangle().fill(Theme.gold)
                            }.clipShape(Capsule())
                        }.frame(height: 18)
                        Text("\(Money.big(d.pub)) is owed to investors, banks and foreign governments. The other \(Money.big(d.intra)) is owed to the government’s own trust funds (Social Security, Medicare, federal pensions): IOUs that come due as benefits are paid.")
                            .font(.footnote).foregroundStyle(Theme.mute)
                    }.card()
                }
                if let hist = store.feed.hist, let mx = hist.last?.last, mx > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Debt in mid-December, by year").font(.headline)
                        ForEach(hist, id: \.self) { r in
                            if r.count >= 2 {
                                HStack(spacing: 8) {
                                    Text(String(Int(r[0]))).font(.caption.monospacedDigit()).frame(width: 40, alignment: .leading)
                                    GeometryReader { g in Capsule().fill(r == hist.last! ? Theme.accent : Theme.dim.opacity(0.5)).frame(width: g.size.width * r[1] / mx) }.frame(height: 12)
                                    Text("$\(String(format: "%.1f", r[1]))T").font(.caption.monospacedDigit()).frame(width: 56, alignment: .trailing)
                                }
                            }
                        }
                    }.card()
                }
                let rows = store.feed.stateRows
                if let top = rows.first?.amount, top > 0 {
                    let mine = user.state.isEmpty ? store.feed.home?.st ?? "" : user.state
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Federal award dollars by state").font(.headline)
                        Text("USAspending totals for contracts, grants, loans and other awards to recipients in each state.\(rows.firstIndex { $0.code == mine }.map { " \(rows[$0].name) ranks #\($0 + 1) of \(rows.count)." } ?? "")")
                            .font(.footnote).foregroundStyle(Theme.mute)
                        ForEach(Array(rows.enumerated()), id: \.element.code) { i, s in
                            HStack(spacing: 8) {
                                Text("\(i + 1)").font(.caption2.monospacedDigit()).foregroundStyle(Theme.dim).frame(width: 22, alignment: .leading)
                                Text(s.name).font(.caption.weight(s.code == mine ? .bold : .regular)).frame(width: 110, alignment: .leading).lineLimit(1)
                                GeometryReader { g in Capsule().fill(s.code == mine ? Theme.accent : Theme.dim.opacity(0.45)).frame(width: max(2, g.size.width * max(0, s.amount) / top)) }.frame(height: 8)
                                Text(Money.big(s.amount).replacingOccurrences(of: " billion", with: "B").replacingOccurrences(of: " million", with: "M")).font(.caption2.monospacedDigit()).frame(width: 64, alignment: .trailing)
                            }
                        }
                    }.card()
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .navigationTitle("The bill nobody mails you")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct Sparkline: View {
    let values: [Double]
    var body: some View {
        GeometryReader { g in
            if values.count > 1, let lo = values.min(), let hi = values.max() {
                let span = max(hi - lo, 1)
                Path { p in
                    for (i, v) in values.enumerated() {
                        let pt = CGPoint(x: g.size.width * CGFloat(i) / CGFloat(values.count - 1), y: g.size.height - 4 - (g.size.height - 8) * CGFloat((v - lo) / span))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
        }
        .accessibilityLabel("Debt over the last 30 reporting days")
    }
}
