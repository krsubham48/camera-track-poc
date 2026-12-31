import HandCore
import SwiftUI
import simd

struct Footer: View {
    let model: AppModel
    @State private var tuningShown = false

    private var message: String {
        model.notice ?? model.cameraMessage
            ?? (model.activity.help + (model.hands.isEmpty ? "  ·  Show your hands to the camera." : ""))
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(message)
                .font(.callout)
                .foregroundStyle(model.notice == nil ? .secondary : .primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
            Menu("Saved files") {
                Button("Sketches") { Library.reveal(.picturesDirectory) }
                Button("Recordings") { Library.reveal(.musicDirectory) }
            }
            .fixedSize()
            Button("Tuning", systemImage: "slider.horizontal.3") { tuningShown.toggle() }
                .popover(isPresented: $tuningShown) { TuningPanel(model: model) }
        }
        .padding(8)
    }
}

private struct TuningPanel: View {
    @Bindable var model: AppModel

    /// The live thumb-to-index gap of the first tracked hand, to set the pinch slider against.
    private var gap: Double? {
        model.hands.lazy.filter { $0.id != AppModel.mouseID }.compactMap { tracked in
            guard let thumb = tracked.hand[.thumbTip], let index = tracked.hand[.indexTip] else { return nil }
            return simd_distance(thumb, index) / tracked.hand.size
        }.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            row("Pinch distance", value: $model.tuning.pinch, in: 0.2...0.6,
                hint: "Gap now: " + (gap.map { String(format: "%.2f", $0) } ?? "no hand") + ". Set this a little above your pinched value.")
            row("Responsiveness", value: $model.tuning.smoothing, in: 0.4...5,
                hint: "Lower steadies a shaky pointer; higher cuts lag.")
            row("Drum strike speed", value: $model.tuning.drumSpeed, in: 0.3...2,
                hint: "Lower it if hits are missed; raise it if drums fire by accident.")
            row("Drum prediction", value: $model.tuning.drumLead, in: 0...0.1,
                hint: "Raise it if drums sound late.")
            Button("Reset to defaults") { model.tuning = Tuning() }
        }
        .padding()
        .frame(width: 320)
    }

    private func row(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue, format: .number.precision(.fractionLength(2))).monospacedDigit()
            }
            Slider(value: value, in: range)
            Text(hint).font(.caption).foregroundStyle(.secondary)
        }
    }
}
