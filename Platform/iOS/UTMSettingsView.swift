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
                    header

                    settingsGroup(
                        title: "SYSTEM",
                        subtitle: "Engine configuration and compatibility",
                        symbol: "gearshape.2",
                        tint: .orange
                    ) {
                        Button {
                            showSystemSettings = true
                        } label: {
                            HStack(spacing: 13) {
                                iconTile("slider.horizontal.3", tint: .orange)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("All settings")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text("Open the complete UTM engine settings")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    settingsGroup(
                        title: "ABOUT",
                        subtitle: "Your OrbitVM installation",
                        symbol: "circle.hexagongrid",
                        tint: .cyan
                    ) {
                        infoRow(
                            title: "OrbitVM",
                            detail: "A virtual machine manager powered by the UTM engine.",
                            symbol: "desktopcomputer"
                        )
                        Divider().overlay(Color.primary.opacity(0.06))
                        infoRow(
                            title: "Machine compatibility",
                            detail: "Existing .UTM packages remain supported.",
                            symbol: "shippingbox"
                        )
                    }

                    Text("OrbitVM's advanced engine options are available in All settings. Interface controls will appear here as they become available.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 2)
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "circle.hexagongrid.fill")
                    .font(.system(size: 12, weight: .semibold))
                Text("ORBITVM / CONTROL CENTER")
                    .font(.system(size: 10, weight: .heavy))
                    .tracking(1.8)
            }
            .foregroundStyle(Color.cyan)

            Text("Make it yours.")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .tracking(-1)

            Text("Manage your virtual machine environment and engine preferences.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 18)
        .padding(.bottom, 2)
    }

    private func settingsGroup<Content: View>(
        title: String,
        subtitle: String,
        symbol: String,
        tint: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: symbol).foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(1.4)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 14)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
        }
    }

    private func iconTile(_ symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 42, height: 42)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func infoRow(title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 13) {
            iconTile(symbol, tint: .cyan)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
    }
}

struct UTMSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        UTMSettingsView()
    }
}
