import SwiftUI

struct JoystickView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var drag = CGSize.zero

    private let radius: CGFloat = 82

    var body: some View {
        @Bindable var joystick = model.joystick
        NavigationStack {
            VStack(spacing: 22) {
                VStack(spacing: 4) {
                    Text("Manual movement").font(.title2.bold())
                    Text(joystick.isRunning ? "Drag the control to move. Release to slow down." : "Choose a starting point on the map first.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                ZStack {
                    Circle().fill(.quaternary).frame(width: radius * 2, height: radius * 2)
                    Circle().stroke(.secondary.opacity(0.35), lineWidth: 1).frame(width: radius * 2, height: radius * 2)
                    Image(systemName: "arrow.up").foregroundStyle(.secondary).offset(y: -radius + 14)
                    Circle().fill(.tint).frame(width: 58, height: 58).shadow(radius: 5)
                        .offset(drag)
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let vector = Self.clamped(value.translation, radius: radius - 29)
                                drag = vector
                                joystick.setInput(x: vector.width / (radius - 29), y: vector.height / (radius - 29))
                            }
                            .onEnded { _ in
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.65)) { drag = .zero }
                                joystick.setInput(x: 0, y: 0)
                            })
                }
                .accessibilityLabel("Manual movement joystick")
                VStack(spacing: 8) {
                    HStack { Text("Maximum speed"); Spacer(); Text("\(Int(joystick.maximumSpeedKmh)) km/h").monospacedDigit() }
                    Slider(value: $joystick.maximumSpeedKmh, in: 2...120, step: 1)
                }
                .padding(.horizontal)
                if joystick.isRunning {
                    HStack {
                        Label("\(Int(joystick.speedKmh.rounded())) km/h", systemImage: "speedometer")
                        Spacer()
                        Label("\(Int(joystick.heading.rounded()))°", systemImage: "location.north")
                    }.font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer()
                Button(role: .destructive) {
                    model.stopJoystick()
                    dismiss()
                } label: {
                    Label("Stop manual movement", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!joystick.isRunning)
            }
            .padding(24)
            .navigationTitle("Joystick")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { model.stopJoystick(); dismiss() } } }
            .onDisappear { joystick.setInput(x: 0, y: 0) }
        }
        .presentationDetents([.medium, .large])
    }

    private static func clamped(_ value: CGSize, radius: CGFloat) -> CGSize {
        let length = hypot(value.width, value.height)
        guard length > radius else { return value }
        let scale = radius / length
        return CGSize(width: value.width * scale, height: value.height * scale)
    }
}
