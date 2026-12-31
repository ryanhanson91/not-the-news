import SwiftUI

/// Viral check and Debunked. We rate the story or the claim, never the outlet or the person.
struct ChecksView: View {
    @Environment(FeedStore.self) private var store
    @Binding var showMe: Bool
    @State private var mode = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Masthead(title: mode == 0 ? "Viral check" : "Debunked")
                Picker("Show", selection: $mode) { Text("Viral check").tag(0); Text("Debunked").tag(1) }
                    .pickerStyle(.segmented).padding(.vertical, 12)
                if mode == 0 {
                    Text("The stories everyone is sharing, rated on two questions: is it true, and does it deserve the attention? We list who reported each story and where they sit, then rate the story itself.")
                        .font(.subheadline).foregroundStyle(Theme.mute)
                    let xs = store.feed.viral ?? []
                    if xs.isEmpty { EmptyNote(text: "No stories are spreading across the spectrum right now.") }
                    ForEach(xs) { ViralCard(v: $0).padding(.top, 14) }
                } else {
                    Text("Claims that spread widely but don’t hold up, from any direction and including claims by officials. Each links to the fact-check or public record that settles it.")
                        .font(.subheadline).foregroundStyle(Theme.mute)
                    let xs = store.feed.debunk ?? []
                    if xs.isEmpty { EmptyNote(text: "Nothing new this week.") }
                    ForEach(xs) { DebunkRow(d: $0) }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .screen()
        .refreshable { await store.refresh(force: true) }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { MeButton(showMe: $showMe) } }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ViralCard: View {
    let v: Viral
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Pill(text: Copy.truth[v.truth] ?? v.truth, color: truthColor)
                Pill(text: Copy.deserve[v.deserve] ?? v.deserve, color: Theme.gold)
                Spacer()
                Text(Day.short(v.d)).font(.caption).foregroundStyle(Theme.dim)
            }
            Text(v.h).font(.head(21)).foregroundStyle(Theme.ink)
            if let w = v.why { field("Why it went viral", w) }
            if !compact {
                if let k = v.known { field("What’s confirmed", k) }
                if let o = v.open { field("What’s not known", o) }
                if let s = v.spin, !s.isEmpty { field("Watch for this spin", s) }
                coverage
            }
        }
        .card()
    }
    private var truthColor: Color { v.truth == "real" ? Theme.ok : v.truth == "false" ? Theme.hot : Theme.accent }
    private func field(_ t: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(.caption.weight(.bold)).foregroundStyle(Theme.dim)
            Text(b).font(.subheadline).foregroundStyle(Theme.ink)
        }
    }
    @ViewBuilder private var coverage: some View {
        let src = v.src ?? []
        VStack(alignment: .leading, spacing: 8) {
            Text("Who’s reporting it").font(.subheadline.weight(.bold))
            ForEach(["L", "C", "R"], id: \.self) { lean in
                let xs = src.filter { $0.lean == lean }
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(Copy.lean[lean] ?? lean) (\(xs.count))").font(.caption.weight(.bold)).foregroundStyle(lean == "L" ? Theme.dem : lean == "R" ? Theme.rep : Theme.mute)
                    if xs.isEmpty { Text("None found yet").font(.caption).italic().foregroundStyle(Theme.dim) }
                    ForEach(xs, id: \.self) { s in SourceLink(title: s.n, url: s.u) }
                }
            }
            let other = src.filter { !["L", "C", "R"].contains($0.lean) }
            if !other.isEmpty {
                Text("Also").font(.caption.weight(.bold)).foregroundStyle(Theme.dim)
                ForEach(other, id: \.self) { s in SourceLink(title: "\(s.n) (\(Copy.lean[s.lean] ?? s.lean))", url: s.u) }
            }
        }
        .padding(12).background(Theme.bg2, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct DebunkRow: View {
    let d: Debunk
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Pill(text: d.r, color: Theme.hot); Spacer(); Text(Day.short(d.d)).font(.caption).foregroundStyle(Theme.dim) }
            Text(d.claim).font(.head(17)).foregroundStyle(Theme.ink)
            if let w = d.who { Text("Spread by: \(w)").font(.caption).foregroundStyle(Theme.dim) }
            if let t = d.truth { Text(t).font(.subheadline).foregroundStyle(Theme.mute) }
            SourceLink(title: "Checked by \(d.by ?? "a fact-checker")", url: d.u)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}
