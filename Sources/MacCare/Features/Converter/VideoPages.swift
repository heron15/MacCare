// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI
import UniformTypeIdentifiers

struct CompressVideoView: View {
    @Environment(ConverterStore.self) private var store

    var body: some View {
        @Bindable var store = store
        QueuePage(
            queue: store.videos, dropTitle: "Drop videos here", symbol: "film", types: [.movie],
            footer: "A video that is already smaller than the chosen size keeps its size, but still takes less space. The result is an MP4 that plays everywhere.",
            convert: store.compressVideos
        ) {
            Picker("Size", selection: $store.videoOptions.size) { ForEach(VideoOptions.Size.allCases) { Text($0.title).tag($0) } }
            Toggle("Remove the sound", isOn: $store.videoOptions.removesSound)
        }
    }
}

struct CutVideoView: View {
    @Environment(ConverterStore.self) private var store

    var body: some View {
        @Bindable var store = store
        QueuePage(
            queue: store.cuts, dropTitle: "Drop videos here", symbol: "film", types: [.movie],
            footer: "The video is not encoded again, so cutting is fast and loses no quality. The part can start up to a second or two earlier than you ask, at the nearest full picture.",
            convert: store.cutVideos
        ) {
            TimeField(title: "From", text: $store.cutStart, prompt: "Beginning")
            TimeField(title: "To", text: $store.cutEnd, prompt: "End")
        }
    }
}

struct VideoToGIFView: View {
    @Environment(ConverterStore.self) private var store

    var body: some View {
        @Bindable var store = store
        QueuePage(
            queue: store.gifs, dropTitle: "Drop videos here", symbol: "film", types: [.movie],
            footer: "A GIF can be \(Int(VideoConverter.longestGIF)) seconds long at most, and gets large quickly. Fewer pictures per second and a smaller width keep it light.",
            convert: store.makeGIFs
        ) {
            TimeField(title: "From", text: $store.gifStart, prompt: "Beginning")
            TimeField(title: "To", text: $store.gifEnd, prompt: "End")
            Picker("Width", selection: $store.gifOptions.width) {
                ForEach([320, 480, 640, 800, 1000], id: \.self) { Text("\(String($0)) pixels").tag($0) }
            }
            Picker("Pictures per second", selection: $store.gifOptions.framesPerSecond) {
                ForEach([8, 12, 15, 20], id: \.self) { Text(String($0)).tag($0) }
            }
        }
    }
}

struct VideoToSoundView: View {
    @Environment(ConverterStore.self) private var store

    var body: some View {
        QueuePage(queue: store.sounds, dropTitle: "Drop videos here", symbol: "film", types: [.movie], convert: store.extractSound) {
            LabeledContent("Saved as", value: "M4A, which plays everywhere")
        }
    }
}

private struct TimeField: View {
    let title: String
    @Binding var text: String
    let prompt: String

    var body: some View {
        TextField(title, text: $text, prompt: Text(prompt)).help("A time such as 0:05, 1:20 or 75 for seconds")
    }
}
