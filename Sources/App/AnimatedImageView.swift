// SPDX-License-Identifier: GPL-3.0-only
//
//  AnimatedImageView.swift
//  A lightweight animated-image view that plays GIFs (and shows static
//  images) by decoding frames with ImageIO. Used for wallpaper previews.
//

import SwiftUI
import UIKit
import ImageIO

struct AnimatedImageView: UIViewRepresentable {
    let url: URL?
    var contentMode: UIView.ContentMode = .scaleAspectFit

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = contentMode
        view.clipsToBounds = true
        view.backgroundColor = .clear
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {
        uiView.contentMode = contentMode
        context.coordinator.load(url, into: uiView)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var currentURL: URL?
        private var task: URLSessionDataTask?

        func load(_ url: URL?, into view: UIImageView) {
            guard currentURL != url else { return }
            currentURL = url
            task?.cancel()
            view.image = nil
            guard let url else { return }
            if let cached = AnimatedImageCache.shared.image(for: url) { view.image = cached; return }
            let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
            task = URLSession.shared.dataTask(with: request) { data, _, _ in
                guard let data, let image = Self.decode(data) else { return }
                AnimatedImageCache.shared.store(image, for: url)
                DispatchQueue.main.async { view.image = image }
            }
            task?.resume()
        }

        private static func decode(_ data: Data) -> UIImage? {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
                return UIImage(data: data)
            }
            let count = CGImageSourceGetCount(source)
            guard count > 1 else { return UIImage(data: data) }
            var frames: [UIImage] = []
            var duration: Double = 0
            for index in 0..<count {
                guard let cg = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
                frames.append(UIImage(cgImage: cg))
                duration += frameDuration(source, index)
            }
            guard !frames.isEmpty else { return UIImage(data: data) }
            if duration <= 0 { duration = Double(frames.count) * 0.1 }
            return UIImage.animatedImage(with: frames, duration: duration)
        }

        private static func frameDuration(_ source: CGImageSource, _ index: Int) -> Double {
            guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else { return 0.1 }
            let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let webp = props[kCGImagePropertyWebPDictionary] as? [CFString: Any]
            let dict = gif ?? webp
            let unclamped = dict?[kCGImagePropertyGIFUnclampedDelayTime] as? Double
            let clamped = dict?[kCGImagePropertyGIFDelayTime] as? Double
            let value = unclamped ?? clamped ?? 0.1
            return value < 0.011 ? 0.1 : value
        }
    }
}

final class AnimatedImageCache {
    static let shared = AnimatedImageCache()
    private let cache: NSCache<NSURL, UIImage> = {
        let c = NSCache<NSURL, UIImage>()
        c.countLimit = 120
        return c
    }()
    func image(for url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }
    func store(_ image: UIImage, for url: URL) { cache.setObject(image, forKey: url as NSURL) }
}
