import SwiftUI

struct SettingsView: View {
    @AppStorage("blurPercent") private var blurPercent = 1.5
    @AppStorage("stripGPS") private var stripGPS = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Blur strength")
                        Spacer()
                        Text("\(blurPercent, specifier: "%.1f")%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    // No `step:` on purpose: a stepped slider draws one tick mark per step,
                    // and with this many steps they end up unevenly spaced.
                    Slider(value: $blurPercent, in: 0.5...5) {
                        EmptyView()
                    } minimumValueLabel: {
                        Text("Light").font(.caption).foregroundStyle(.secondary)
                    } maximumValueLabel: {
                        Text("Heavy").font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Blur strength")

                    Text("Measured relative to the photo’s longer side, so small screenshots and large camera photos get a comparable look.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }

            Section {
                Toggle("Remove location (GPS) data when exporting", isOn: $stripGPS)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }
}
