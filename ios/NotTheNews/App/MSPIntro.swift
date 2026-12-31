import SwiftUI

// PLACEHOLDER. Replace this file, byte for byte, with MSPIntro.swift from the MSPIntroKit in the native
// packet, and add MSP_Intro.mp4 (and MSP_Intro_Landscape.mp4 if the kit has it) to Resources. The real
// kit plays the studio's opening credit. This stand-in shows the studio name for 1.4 seconds so the app
// runs end to end until the kit is dropped in. Keep the same initializer: MSPIntro(onFinish:).
struct MSPIntro: View {
    let onFinish: () -> Void
    @State private var shown = false
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 6) {
                Text("MINIMAL STYLE").font(.system(size: 15, weight: .heavy)).kerning(4)
                Text("PUBLISHING").font(.system(size: 11, weight: .semibold)).kerning(6).opacity(0.7)
            }
            .foregroundStyle(.white)
            .opacity(shown ? 1 : 0)
        }
        .accessibilityLabel("Minimal Style Publishing")
        .task {
            withAnimation(.easeIn(duration: 0.4)) { shown = true }
            try? await Task.sleep(for: .seconds(1.4))
            onFinish()
        }
        .onTapGesture { onFinish() }
    }
}
