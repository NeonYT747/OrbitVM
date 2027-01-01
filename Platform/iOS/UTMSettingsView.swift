//
// Copyright © 2022 osy. All rights reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

import SwiftUI

struct UTMSettingsView: View {
    @Environment(\.presentationMode) private var presentationMode: Binding<PresentationMode>
    @State private var showSystemSettings = false

    private var hasContainer: Bool {
        #if WITH_JIT
        jb_has_container()
        #else
        true
        #endif
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("ORBITVM / CONTROL CENTER")
                            .font(.system(size: 10, weight: .heavy)).tracking(2).foregroundStyle(Color.cyan)
                        Text("Make it yours.")
                            .font(.system(size: 32, weight: .bold, design: .rounded)).tracking(-1)
                        Text("Tune the experience and manage the settings behind your virtual machines.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.top, 18)

                    VStack(alignment: .leading, spacing: 12) {
                        settingsGroup(title: "EXPERIENCE", subtitle: "Interface and interaction", symbol: "slider.horizontal.3", tint: .cyan) {
                            settingsRow("Appearance", detail: "System appearance and interface style", symbol: "circle.lefthalf.filled")
                            settingsRow("Layout", detail: "OrbitVM interface and classic layout", symbol: "rectangle.3.group")
                        }
                        settingsGroup(title: "VIRTUAL MACHINES", subtitle: "Runtime and display preferences", symbol: "desktopcomputer", tint: Color(red: 0.62, green: 0.55, blue: 1.0)) {
                            settingsRow("Performance", detail: "Runtime behaviour and resource usage", symbol: "gauge.with.needle")
                            settingsRow("Display & Console", detail: "Scaling, terminal font and colours", symbol: "display")
                            settingsRow("Background behaviour", detail: "What happens when OrbitVM is inactive", symbol: "moon")
                        }
                        settingsGroup(title: "ADVANCED", subtitle: "Original engine and compatibility options", symbol: "gearshape.2", tint: .orange) {
                            Button {
                                showSystemSettings = true
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "list.bullet.rectangle").foregroundStyle(.orange).frame(width: 24)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("All settings").font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                                        Text("Open the complete engine settings panel").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("OrbitVM is based on the UTM virtual machine engine. Existing machine files remain compatible.")
                        .font(.caption).foregroundStyle(.tertiary)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { presentationMode.wrappedValue.dismiss() }
                }
            }
            .background(
                NavigationLink(isActive: $showSystemSettings) {
                    IASKAppSettings()
                        .navigationTitle("All settings")
                        .navigationBarTitleDisplayMode(.inline)
                        .appSettingsShowPrivacyLink(hasContainer)
                } label: { EmptyView() }
                .hidden()
            )
        }
        .navigationViewStyle(.stack)
    }

    private func settingsGroup<Content: View>(title: String, subtitle: String, symbol: String, tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: symbol).foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 10, weight: .heavy)).tracking(1.4)
                    Text(subtitle).font(.caption2).foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 14)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func settingsRow(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("COMING NEXT").font(.system(size: 8, weight: .heavy)).tracking(0.6).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 13)
    }
}

struct UTMSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        UTMSettingsView()
    }
}
