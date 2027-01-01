//
// Copyright © 2020 osy. All rights reserved.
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

struct VMCardView: View {
    @ObservedObject var vm: VMData
    @EnvironmentObject private var data: UTMData
    
    #if os(macOS)
    typealias PlatformImage = NSImage
    #else
    typealias PlatformImage = UIImage
    #endif
    
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.cyan.opacity(0.11))
                    .frame(width: 58, height: 58)
                if vm.isShortcut {
                    Logo(logo: PlatformImage(contentsOfURL: vm.detailsIconUrl))
                        .overlay(alignment: .bottomLeading) {
                            Image(systemName: "arrowshape.turn.up.forward.fill")
                                .font(.system(size: 9, weight: .bold))
                                .padding(4)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: Circle())
                        }
                } else {
                    Logo(logo: PlatformImage(contentsOfURL: vm.detailsIconUrl))
                }
            }
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 5) {
                Text(vm.detailsTitleLabel)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(vm.detailsSubtitleLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Circle()
                        .fill(vm.isStopped ? Color.secondary.opacity(0.55) : (vm.isBusy ? Color.orange : Color.green))
                        .frame(width: 6, height: 6)
                    Text(vm.isStopped ? "STOPPED" : (vm.isBusy ? "WORKING" : "RUNNING"))
                        .font(.system(size: 9, weight: .heavy))
                        .tracking(0.9)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 4)
            if vm.isStopped {
                #if !os(visionOS)
                Button {
                    data.run(vm: vm)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 42, height: 42)
                        .background(Color.cyan, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Run")
                .accessibilityIdentifier(UTMAccessibilityID.Library.run(named: vm.detailsTitleLabel))
                #endif
            } else if vm.isBusy {
                Spinner(size: .large)
                    .frame(width: 42, height: 42)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        #if os(iOS)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1)
        }
        #else
        .padding([.top, .bottom], 10)
        #endif
        .buttonStyle(.plain)
        #if os(macOS)
        .onDoubleClick { data.run(vm: vm) }
        .accessibilityElement(children: .contain)
        #else
        .simultaneousGesture(TapGesture(count: 2).onEnded { data.run(vm: vm) })
        #endif
        .accessibilityIdentifier(UTMAccessibilityID.Library.card(named: vm.detailsTitleLabel))
    }
}

#if os(macOS)
struct Logo: View {
    let logo: NSImage?
    
    var body: some View {
        Group {
            if logo != nil {
                Image(nsImage: logo!)
                    .resizable()
                    .frame(width: 30.0, height: 30.0)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "desktopcomputer")
                    .resizable()
                    .frame(width: 30.0, height: 30.0)
                    .foregroundColor(.accentColor)
            }
        }
    }
}
#else // iOS
struct Logo: View {
    let logo: UIImage?
    
    var body: some View {
        Group {
            if logo != nil {
                Image(uiImage: logo!)
                    .resizable()
                    .frame(width: 30.0, height: 30.0)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "desktopcomputer")
                    .resizable()
                    .frame(width: 30.0, height: 30.0)
            }
        }
    }
}
#endif

struct VMCardView_Previews: PreviewProvider {
    static var previews: some View {
        VMCardView(vm: VMData(from: .empty))
    }
}
