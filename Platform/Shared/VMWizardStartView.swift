//
// Copyright © 2021 osy. All rights reserved.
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
#if canImport(Virtualization)
import Virtualization
#endif

struct VMWizardStartView: View {
    @ObservedObject var wizardState: VMWizardState

    var isVirtualizationSupported: Bool {
        #if os(macOS)
        VZVirtualMachine.isSupported && !processIsTranslated()
        #else
        UTMCapabilities.current.contains(.hasHypervisorSupport)
        #endif
    }

    var isEmulationSupported: Bool {
        #if !WITH_JIT
        true
        #else
        Main.jitAvailable
        #endif
    }

    private var pageBackground: Color {
        #if os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color(uiColor: .systemGroupedBackground)
        #endif
    }

    private var cardBackground: Color {
        #if os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color(uiColor: .secondarySystemGroupedBackground)
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ORBITVM / NEW MACHINE")
                        .font(.system(size: 10, weight: .heavy)).tracking(2).foregroundStyle(Color.cyan)
                    Text("What are we\nrunning today?")
                        .font(.system(size: 34, weight: .bold, design: .rounded)).tracking(-1)
                    Text("Choose how OrbitVM should run your operating system.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.top, 18)

                VStack(alignment: .leading, spacing: 12) {
                    sectionLabel("CHOOSE A MODE")
                    modeCard(
                        title: "Virtualize",
                        subtitle: "Native speed. Runs an OS built for your device's CPU architecture.",
                        symbol: "bolt.fill",
                        tint: .cyan,
                        detail: isVirtualizationSupported ? "AVAILABLE" : "NOT AVAILABLE",
                        enabled: isVirtualizationSupported
                    ) {
                        wizardState.useVirtualization = true
                        wizardState.next()
                    }
                    .accessibilityIdentifier(UTMAccessibilityID.Wizard.virtualize)

                    modeCard(
                        title: "Emulate",
                        subtitle: "Run different CPU architectures with broader compatibility.",
                        symbol: "cpu",
                        tint: Color(red: 0.62, green: 0.55, blue: 1.0),
                        detail: isEmulationSupported ? "AVAILABLE" : "NOT AVAILABLE",
                        enabled: isEmulationSupported
                    ) {
                        wizardState.useVirtualization = false
                        wizardState.next()
                    }
                    .accessibilityIdentifier(UTMAccessibilityID.Wizard.emulate)
                }

                if !isEmulationSupported || !isVirtualizationSupported {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                        Text(!isEmulationSupported && !isVirtualizationSupported
                             ? "This device cannot currently start a VM in this build. Check the installation and JIT setup."
                             : (!isVirtualizationSupported ? "Virtualization is not supported on this system." : "Emulation is unavailable in this build."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                }

                VStack(alignment: .leading, spacing: 12) {
                    sectionLabel("ALREADY HAVE A MACHINE?")
                    Button {
                        NotificationCenter.default.post(name: NSNotification.OpenVirtualMachine, object: nil)
                    } label: {
                        HStack(spacing: 14) {
                            iconTile("folder", tint: .cyan)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Open a .UTM file").font(.system(size: 16, weight: .semibold))
                                Text("Import a machine package from Files").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .padding(15)
                        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(UTMAccessibilityID.Wizard.open)

                    Link(destination: URL(string: "https://github.com/utmapp/vm-downloads/releases")!) {
                        HStack(spacing: 14) {
                            iconTile("square.and.arrow.down", tint: Color(red: 0.62, green: 0.55, blue: 1.0))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Browse prebuilt machines").font(.system(size: 16, weight: .semibold))
                                Text("Get a ready-to-use VM package").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .padding(15)
                        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18))
                    }
                }
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 20)
        }
        .background(pageBackground)
        .navigationTitle("New machine")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func sectionLabel(_ value: String) -> some View {
        Text(value).font(.system(size: 10, weight: .heavy)).tracking(1.6).foregroundStyle(.secondary)
    }

    private func iconTile(_ symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 44, height: 44)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
    }

    private func modeCard(title: String, subtitle: String, symbol: String, tint: Color, detail: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                iconTile(symbol, tint: tint)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(title).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(.primary)
                        Text(detail).font(.system(size: 8, weight: .heavy)).tracking(0.8)
                            .foregroundStyle(enabled ? tint : .secondary)
                            .padding(.horizontal, 7).padding(.vertical, 4)
                            .background(tint.opacity(enabled ? 0.12 : 0.06), in: Capsule())
                    }
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 2)
                Image(systemName: "arrow.right").font(.system(size: 13, weight: .bold)).foregroundStyle(tint)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(tint.opacity(0.24), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.55)
    }

    private func processIsTranslated() -> Bool {
        let key = "sysctl.proc_translated"
        var ret = Int32(0)
        var size: Int = 0
        sysctlbyname(key, nil, &size, nil, 0)
        let result = sysctlbyname(key, &ret, &size, nil, 0)
        if result == -1 { return false }
        return ret != 0
    }
}

struct VMWizardStartView_Previews: PreviewProvider {
    @StateObject static var wizardState = VMWizardState()
    static var previews: some View {
        VMWizardStartView(wizardState: wizardState)
    }
}
