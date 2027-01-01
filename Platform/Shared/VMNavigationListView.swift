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
import TipKit

struct VMNavigationListView: View {
    @EnvironmentObject private var data: UTMData
    @State private var confirmAction: ConfirmAction?

    var body: some View {
        if #available(iOS 16, macOS 13, *) {
            CompatibleNavigationSplitView {
                List(selection: $data.selectedVM) {
                    listBody
                }.modifier(VMListModifier())
            } detail: {
                if let vm = data.selectedVM {
                    VMDetailsView(vm: vm)
                } else {
                    VMPlaceholderView()
                    #if os(visionOS)
                        .toolbar {
                            UTMPreferenceButtonToolbarContent()
                        }
                    #endif
                }
            }.navigationSplitViewStyle(.balanced)
        } else {
            NavigationView {
                List {
                    listBody
                }.modifier(VMListModifier())
                VMPlaceholderView()
            }
        }
    }
    
    @ViewBuilder private var listBody: some View {
        #if os(iOS)
        orbitHeader
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        if data.virtualMachines.isEmpty && data.pendingVMs.isEmpty {
            orbitEmptyState
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        #endif

        ForEach(data.virtualMachines) { vm in
            if !vm.isLoaded {
                UTMUnavailableVMView(vm: vm)
            } else {
                if #available(iOS 16, macOS 13, visionOS 1, *) {
                    VMCardView(vm: vm)
                        .modifier(VMContextMenuModifier(vm: vm))
                        .tag(vm)
                        #if os(iOS)
                        .listRowInsets(EdgeInsets(top: 5, leading: 14, bottom: 5, trailing: 14))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        #endif
                        .swipeActions {
                            Button(role: .destructive) {
                                confirmAction = .confirmDeleteVM(vm: vm)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                } else {
                    NavigationLink(
                        destination: VMDetailsView(vm: vm),
                        tag: vm,
                        selection: $data.selectedVM,
                        label: { VMCardView(vm: vm) })
                    .modifier(VMContextMenuModifier(vm: vm))
                }
            }
        }.onMove(perform: move)
        .modifier(VMConfirmActionModifier(confirmAction: $confirmAction, workaroundSwipeBug: true, onConfirm: { _ in }))

        if data.pendingVMs.count > 0 {
            Section(header: Text("Pending")) {
                ForEach(data.pendingVMs, id: \.name) { vm in
                    UTMPendingVMView(vm: vm)
                }.onDelete(perform: cancel)
            }.transition(.opacity)
        }
    }

    #if os(iOS)
    private var orbitHeader: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("ORBITVM")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(2.6)
                        .foregroundStyle(Color.cyan)
                    Text("Your virtual\nuniverse.")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .tracking(-1.2)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Everything you run, in one place.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                ZStack {
                    Circle().fill(Color.cyan.opacity(0.10)).frame(width: 76, height: 76)
                    Circle().stroke(Color.cyan.opacity(0.35), lineWidth: 1).frame(width: 58, height: 58)
                    Image(systemName: "circle.hexagongrid.fill")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(Color.cyan)
                }
                .padding(.top, 5)
            }
            HStack(spacing: 0) {
                metric(value: "\(data.virtualMachines.count)", label: "MACHINES")
                Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1, height: 30)
                metric(value: "\(data.pendingVMs.count)", label: "DOWNLOADING")
                Spacer(minLength: 8)
                Text(editionLabel)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(Color.cyan)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Color.cyan.opacity(0.10), in: Capsule())
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                Circle()
                    .fill(Color.cyan.opacity(0.08))
                    .frame(width: 180, height: 180)
                    .blur(radius: 24)
                    .offset(x: 55, y: -75)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.primary.opacity(0.07), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private func metric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 21, weight: .bold, design: .rounded)).foregroundStyle(.primary)
            Text(label).font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(.secondary)
        }
        .frame(minWidth: 90, alignment: .leading)
    }

    @ViewBuilder
    private var orbitEmptyState: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("GET STARTED").font(.system(size: 10, weight: .heavy)).tracking(1.8).foregroundStyle(Color.cyan)
                Spacer()
                Image(systemName: "sparkles").foregroundStyle(Color.cyan)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Nothing here. Yet.")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                Text("Create your first machine or bring an existing .UTM package into OrbitVM.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: { data.newVM() }) {
                HStack {
                    Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                    Text("Create your first VM").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(Color.black)
                .padding(16)
                .background(Color.cyan, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.primary.opacity(0.07), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private var editionLabel: String {
        #if WITH_QEMU_TCI
        return "ORBITVM SE"
        #elseif WITH_REMOTE
        return "REMOTE"
        #else
        return "JIT BUILD"
        #endif
    }
    #endif

    private func move(fromOffsets: IndexSet, toOffset: Int) {
        data.listMove(fromOffsets: fromOffsets, toOffset: toOffset)
    }
    
    private func delete(indexSet: IndexSet) {
        let selected = data.virtualMachines[indexSet]
        for vm in selected {
            data.busyWorkAsync {
                try await data.delete(vm: vm)
            }
        }
    }
    
    private func cancel(indexSet: IndexSet) {
        let selected = data.pendingVMs[indexSet]
        for vm in selected {
            data.cancelDownload(for: vm)
        }
    }
}

@available(iOS 16, macOS 13, *)
private struct CompatibleNavigationSplitView<Sidebar, Detail> : View where Sidebar : View, Detail : View {
    @State private var columnVisibility: NavigationSplitViewVisibility = .doubleColumn
    
    let sidebar: () -> Sidebar
    let detail: () -> Detail

    init(@ViewBuilder sidebar: @escaping () -> Sidebar, @ViewBuilder detail: @escaping () -> Detail) {
        self.sidebar = sidebar
        self.detail = detail
    }
    
    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, sidebar: sidebar, detail: detail)
    }
}

private struct VMListModifier: ViewModifier {
    @EnvironmentObject private var data: UTMData
    @State private var settingsPresented = false
    @State private var sheetPresented = false
    @State private var donatePresented = false

    private let _donateTip: Any?
    private let _createTip: Any?

    @available(iOS 17, macOS 14, *)
    private var donateTip: UTMTipDonate {
        _donateTip as! UTMTipDonate
    }

    @available(iOS 17, macOS 14, *)
    private var createTip: UTMTipCreateVM {
        _createTip as! UTMTipCreateVM
    }

    init() {
        if #available(iOS 17, macOS 14, *) {
            _donateTip = UTMTipDonate()
            _createTip = UTMTipCreateVM()
        } else {
            _donateTip = nil
            _createTip = nil
        }
    }

    func body(content: Content) -> some View {
        withToolbar(content
        #if os(macOS)
        .frame(minWidth: 250, idealWidth: 350)
        #endif
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.sidebar)
        #endif
        .navigationTitle(productName)
        #if os(macOS)
        .navigationSubtitle(data.selectedVM?.detailsTitleLabel ?? "")
        #endif
        )
        #if os(iOS)
        // SwiftUI bug on iOS 14.4 and previous versions prevents multiple .sheet from working
        .sheet(isPresented: $sheetPresented) {
            if data.showNewVMSheet {
                VMWizardView()
            } else if settingsPresented {
                #if !WITH_REMOTE
                UTMSettingsView()
                #endif
            } else if donatePresented {
                #if !os(macOS) && !WITH_REMOTE
                UTMDonateView()
                #endif
            }
        }
        .onChange(of: data.showNewVMSheet) { newValue in
            if newValue {
                settingsPresented = false
                donatePresented = false
                sheetPresented = true
            }
        }
        .onChange(of: settingsPresented) { newValue in
            if newValue {
                data.showNewVMSheet = false
                donatePresented = false
                sheetPresented = true
            }
        }
        .onChange(of: donatePresented) { newValue in
            if newValue {
                data.showNewVMSheet = false
                settingsPresented = false
                sheetPresented = true
            }
        }
        .onChange(of: sheetPresented) { newValue in
            if !newValue {
                settingsPresented = false
                donatePresented = false
                data.showNewVMSheet = false
            }
        }
        .onReceive(NSNotification.OpenVirtualMachine) { _ in
            sheetPresented = false
        }
        #else
        .sheet(isPresented: $data.showNewVMSheet) {
            VMWizardView()
        }
        #if !os(macOS) && !WITH_REMOTE
        .sheet(isPresented: $donatePresented) {
            UTMDonateView()
        }
        #endif
        .onReceive(NSNotification.OpenVirtualMachine) { _ in
            data.showNewVMSheet = false
        }
        #endif
    }
    
    /// The list's toolbar. On iOS 26 a spacer separates the create and donate buttons. The
    /// availability check is made here, outside the toolbar builder: a conditional inside a
    /// ToolbarContentBuilder needs iOS 16, and the iOS 26-only spacer erased inside the builder
    /// crashes iOS 15 on launch.
    @ViewBuilder
    private func withToolbar<V: View>(_ view: V) -> some View {
        #if os(macOS)
        view.toolbar {
            ToolbarItem(placement: .navigation) {
                newButton
            }
        }
        #elseif WITH_REMOTE // FIXME: implement remote feature
        view.toolbar {
            editItem
        }
        #elseif os(iOS)
        if #available(iOS 26, *) {
            view.toolbar {
                createItem
                ToolbarSpacer(.fixed, placement: .navigationBarLeading)
                donateItem
                settingsItem
                editItem
            }
        } else {
            view.toolbar {
                createItem
                donateItem
                settingsItem
                editItem
            }
        }
        #else // visionOS: no spacer, no settings
        view.toolbar {
            createItem
            donateItem
            editItem
        }
        #endif
    }

    #if !os(macOS)
    #if !WITH_REMOTE
    private var createItem: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            if #available(iOS 17, visionOS 99, *) {
                Button {
                    createTip.invalidate(reason: .actionPerformed)
                    data.newVM()
                } label: {
                    Image(systemName: "plus") // SwiftUI bug: tip won't show up if this is a label
                }.help("Create a new VM")
                .accessibilityIdentifier(UTMAccessibilityID.Library.newVM)
                .popoverTip(createTip, arrowEdge: .top)
            } else {
                newButton
            }
        }
    }

    private var donateItem: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            if #available(iOS 17, visionOS 99, *) {
                Button {
                    donateTip.invalidate(reason: .actionPerformed)
                    donatePresented.toggle()
                } label: {
                    Image(systemName: "heart.fill") // SwiftUI bug: tip won't show up if this is a label
                }.popoverTip(donateTip, arrowEdge: .top) { action in
                    donateTip.invalidate(reason: .actionPerformed)
                    if action.id == "donate" {
                        donatePresented.toggle()
                    }
                }
            } else {
                Button {
                    donatePresented.toggle()
                } label: {
                    Label("Donate", systemImage: "heart.fill")
                }
            }
        }
    }
    #endif

    #if !os(visionOS) && !WITH_REMOTE
    private var settingsItem: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            Button {
                settingsPresented.toggle()
            } label: {
                Label("Settings", systemImage: "gear")
            }
            .accessibilityIdentifier(UTMAccessibilityID.Library.settings)
        }
    }
    #endif

    private var editItem: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            EditButton()
        }
    }
    #endif

    private var newButton: some View {
        Button(action: { data.newVM() }, label: {
            Label("New VM", systemImage: "plus").labelStyle(.iconOnly)
        }).help("Create a new VM")
        .accessibilityIdentifier(UTMAccessibilityID.Library.newVM)
    }
}
