//  MSPIntro.swift
//  Minimal Style Publishing opening credit (1.5 s). Drop-in, no dependencies. iOS 14+.
//
//  Needs MSP_Intro.mp4 and MSP_Intro_Landscape.mp4 in the app target.
//
//  SwiftUI app — add `.mspIntro()` to the root view in your @main App:
//      WindowGroup { ContentView().mspIntro() }
//
//  UIKit app — after window.makeKeyAndVisible():
//      MSPIntro.show(over: window)
//
//  Safe by design: if the video is missing or stalls, the intro removes itself
//  (max 3 s). It is muted, so it never stops the user's music. Tap skips it.

import SwiftUI
import UIKit
import AVFoundation

// MARK: - SwiftUI entry point

public extension View {
    /// Shows the MSP opening credit once per app launch, over this view.
    func mspIntro() -> some View { modifier(MSPIntroModifier()) }
}

struct MSPIntroModifier: ViewModifier {
    @State private var done = false

    func body(content: Content) -> some View {
        ZStack {
            content
            if !done {
                MSPIntroView {
                    withAnimation(.easeOut(duration: 0.3)) { done = true }
                }
                .transition(.opacity)
                .zIndex(999)
            }
        }
    }
}

// MARK: - UIKit entry point

public enum MSPIntro {
    /// Adds the opening credit on top of the window and removes it when finished.
    public static func show(over window: UIWindow?) {
        guard let window = window else { return }
        var host: UIHostingController<MSPIntroView>?
        let intro = MSPIntroView {
            UIView.animate(withDuration: 0.3, animations: {
                host?.view.alpha = 0
            }, completion: { _ in
                host?.view.removeFromSuperview()
                host = nil
            })
        }
        host = UIHostingController(rootView: intro)
        guard let v = host?.view else { return }
        v.frame = window.bounds
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.backgroundColor = MSPIntroView.cream
        window.addSubview(v)
    }
}

// MARK: - The intro view

public struct MSPIntroView: View {
    static let cream = UIColor(red: 246/255, green: 241/255, blue: 232/255, alpha: 1)
    let onFinish: () -> Void

    public init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

    public var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let name = landscape ? "MSP_Intro_Landscape" : "MSP_Intro"
            ZStack {
                Color(MSPIntroView.cream)
                if let url = Bundle.main.url(forResource: name, withExtension: "mp4")
                    ?? Bundle.main.url(forResource: "MSP_Intro", withExtension: "mp4") {
                    MSPPlayerView(url: url, onFinish: onFinish)
                } else {
                    Color.clear.onAppear { onFinish() }   // video missing: skip quietly
                }
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { onFinish() }
        .accessibilityLabel("Minimal Style Publishing")
    }
}

// MARK: - Player (no controls, aspect fill, muted)

final class MSPPlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct MSPPlayerView: UIViewRepresentable {
    let url: URL
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIView(context: Context) -> MSPPlayerUIView {
        let v = MSPPlayerUIView()
        v.backgroundColor = MSPIntroView.cream
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspectFill
        context.coordinator.watch(item)
        player.play()
        return v
    }

    func updateUIView(_ uiView: MSPPlayerUIView, context: Context) {}

    final class Coordinator {
        private let onFinish: () -> Void
        private var token: NSObjectProtocol?
        private var fired = false

        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

        func watch(_ item: AVPlayerItem) {
            token = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
            ) { [weak self] _ in self?.finish() }
            // Never block the app if playback stalls.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.finish() }
        }

        private func finish() {
            guard !fired else { return }
            fired = true
            onFinish()
        }

        deinit { if let token = token { NotificationCenter.default.removeObserver(token) } }
    }
}
