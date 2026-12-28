//
//  LiveContainerSwiftUIApp.swift
//  LiveContainer
//
//  Created by s s on 2025/5/16.
//
import SwiftUI

@main
struct LiveContainerSwiftUIApp : SwiftUI.App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    init() {
        DataManager.shared.model.selectStartupTab()
        let fm = FileManager()
        var tempApps: [LCAppModel] = []
        var tempArm32EmuApps: [LCAppModel] = []
        var tempHiddenApps: [LCAppModel] = []
        var tempURLSchemes: Set<String>? = DataManager.shared.model.multiLCStatus != 2 ? Set() : nil

        do {
            // load apps
            try fm.createDirectory(at: LCPath.bundlePath, withIntermediateDirectories: true)
            let appDirs = try fm.contentsOfDirectory(atPath: LCPath.bundlePath.path)
            for appDir in appDirs {
                if !appDir.hasSuffix(".app") {
                    continue
                }
                let newApp = LCAppInfo(bundlePath: "\(LCPath.bundlePath.path)/\(appDir)")!
                newApp.relativeBundlePath = appDir
                newApp.isShared = false
                let model = LCAppModel(appInfo: newApp)
                if newApp.isHidden {
                    tempHiddenApps.append(model)
                } else {
                    tempApps.append(model)
                    tempURLSchemes?.formUnion(newApp.urlSchemes() as! [String])
                }
                if newApp.is32bitEmulator {
                    tempArm32EmuApps.append(model)
                }
            }
            if LCPath.lcGroupDocPath != LCPath.docPath {
                try fm.createDirectory(at: LCPath.lcGroupBundlePath, withIntermediateDirectories: true)
                let appDirsShared = try fm.contentsOfDirectory(atPath: LCPath.lcGroupBundlePath.path)
                for appDir in appDirsShared {
                    if !appDir.hasSuffix(".app") {
                        continue
                    }
                    let newApp = LCAppInfo(bundlePath: "\(LCPath.lcGroupBundlePath.path)/\(appDir)")!
                    newApp.relativeBundlePath = appDir
                    newApp.isShared = true
                    let model = LCAppModel(appInfo: newApp)
                    if newApp.isHidden {
                        tempHiddenApps.append(model)
                    } else {
                        tempApps.append(model)
                        tempURLSchemes?.formUnion(newApp.urlSchemes() as! [String])
                    }
                    if newApp.is32bitEmulator {
                        tempArm32EmuApps.append(model)
                    }
                }
            }
        } catch {
            NSLog("[LC] error:\(error)")
        }
        
        let model = DataManager.shared.model
        model.apps = model.gridOrder(hidden: false).restore(tempApps, id: \.gridIdentifier)
        model.arm32EmuApps = tempArm32EmuApps
        model.hiddenApps = model.gridOrder(hidden: true).restore(tempHiddenApps, id: \.gridIdentifier)
        if let tempURLSchemes {
            UserDefaults.lcShared().set(Array(tempURLSchemes), forKey: "LCGuestURLSchemes")
        }
        Task {
            await Self.initMiscellaneous()
        }
    }
    private static func initMiscellaneous() async {
        let fm = FileManager()
        var tempAppDataFolderNames : [String] = []
        var tempTweakFolderNames : [String] = []

        do {
            // load document folders
            try fm.createDirectory(at: LCPath.dataPath, withIntermediateDirectories: true)
            let dataDirs = try fm.contentsOfDirectory(atPath: LCPath.dataPath.path)
            for dataDir in dataDirs {
                let dataDirUrl = LCPath.dataPath.appendingPathComponent(dataDir)
                if !dataDirUrl.hasDirectoryPath {
                    continue
                }
                tempAppDataFolderNames.append(dataDir)
            }
            
            // load tweak folders
            try fm.createDirectory(at: LCPath.tweakPath, withIntermediateDirectories: true)
            let tweakDirs = try fm.contentsOfDirectory(atPath: LCPath.tweakPath.path)
            for tweakDir in tweakDirs {
                let tweakDirUrl = LCPath.tweakPath.appendingPathComponent(tweakDir)
                if !tweakDirUrl.hasDirectoryPath {
                    continue
                }
                let folderName = tweakDir.hasSuffix(".disabled") ? String(tweakDir.dropLast(".disabled".count)) : tweakDir
                if folderName.caseInsensitiveCompare(LCAddOn.folderName) != .orderedSame {
                    tempTweakFolderNames.append(folderName)
                }
            }
        } catch {
            NSLog("[LC] error:\(error)")
        }
        
        DataManager.shared.model.appDataFolderNames = tempAppDataFolderNames
        DataManager.shared.model.tweakFolderNames = tempTweakFolderNames
    }
    
    var body: some Scene {
        WindowGroup(id: "Main") {
            LockGateView {
                LCTabView()
                    .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
                    .environmentObject(DataManager.shared.model)
            }
        }
        
        if UIApplication.shared.supportsMultipleScenes, #available(iOS 16.1, *) {
            WindowGroup(id: "appView", for: String.self) { $id in
                if let id {
                    MultitaskAppWindow(id: id)
                }
            }

        }
    }
    
}

// MARK: - Écran de code

struct LockGateView<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    @AppStorage("LCLockPin") private var savedPin = ""
    @State private var unlocked = false
    @State private var firstEntry = ""

    var body: some View {
        ZStack {
            content
            if !unlocked {
                LockScreenView(title: title, onSubmit: handle)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            if !savedPin.isEmpty {
                unlocked = false
            }
        }
    }

    private var title: String {
        if savedPin.isEmpty {
            return firstEntry.isEmpty ? "Crée ton code" : "Confirme ton code"
        }
        return "Entre ton code"
    }

    private func handle(_ code: String) -> Bool {
        if savedPin.isEmpty {
            if firstEntry.isEmpty {
                firstEntry = code
                return true
            } else if firstEntry == code {
                savedPin = code
                firstEntry = ""
                unlocked = true
                return true
            } else {
                firstEntry = ""
                return false
            }
        }
        if code == savedPin {
            unlocked = true
            return true
        }
        return false
    }
}

struct LockScreenView: View {
    let title: String
    let onSubmit: (String) -> Bool

    @State private var input = ""
    @State private var wrong = false

    private let keys = [["1","2","3"],["4","5","6"],["7","8","9"],["","0","⌫"]]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 28) {
                Spacer()
                Text(wrong ? "Code incorrect" : title)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(wrong ? .red : .white)
                HStack(spacing: 18) {
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(i < input.count ? Color.white : Color.clear)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .frame(width: 16, height: 16)
                    }
                }
                Spacer()
                VStack(spacing: 16) {
                    ForEach(keys, id: \.self) { row in
                        HStack(spacing: 24) {
                            ForEach(row, id: \.self) { key in
                                keyButton(key)
                            }
                        }
                    }
                }
                Spacer().frame(height: 40)
            }
        }
    }

    @ViewBuilder
    private func keyButton(_ key: String) -> some View {
        if key.isEmpty {
            Color.clear.frame(width: 78, height: 78)
        } else {
            Button {
                tap(key)
            } label: {
                Text(key)
                    .font(.system(size: 30, weight: .regular))
                    .foregroundColor(.white)
                    .frame(width: 78, height: 78)
                    .background(Circle().fill(Color.white.opacity(0.15)))
            }
        }
    }

    private func tap(_ key: String) {
        wrong = false
        if key == "⌫" {
            if !input.isEmpty { input.removeLast() }
            return
        }
        guard input.count < 4 else { return }
        input += key
        if input.count == 4 {
            let code = input
            input = ""
            if !onSubmit(code) { wrong = true }
        }
    }
}
