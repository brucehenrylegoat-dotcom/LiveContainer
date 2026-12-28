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
            PhoneShell {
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

// MARK: - Mini iPhone

enum PhoneScreen {
    case locked, pin, home, app, settings
}

final class PhoneWallpaperStore: ObservableObject {
    @Published var image: UIImage?
    private let fileURL = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("lc_wallpaper.jpg")

    init() {
        image = UIImage(contentsOfFile: fileURL.path)
    }

    func save(_ newImage: UIImage) {
        if let data = newImage.jpegData(compressionQuality: 0.9) {
            try? data.write(to: fileURL)
        }
        image = newImage
    }
}

struct PhoneWallpaperView: View {
    @ObservedObject var store: PhoneWallpaperStore

    var body: some View {
        GeometryReader { geo in
            if let img = store.image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            } else {
                LinearGradient(colors: [.indigo, .purple, .pink],
                               startPoint: .topLeading,
                               endPoint: .bottomTrailing)
            }
        }
        .ignoresSafeArea()
    }
}

struct PhoneImagePicker: UIViewControllerRepresentable {
    let onPick: (UIImage) -> Void
    @Environment(\.presentationMode) private var presentationMode

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: PhoneImagePicker
        init(_ parent: PhoneImagePicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onPick(img)
            }
            parent.presentationMode.wrappedValue.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.presentationMode.wrappedValue.dismiss()
        }
    }
}

struct PhoneShell<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("LCLockPin") private var savedPin = ""
    @StateObject private var wallpaper = PhoneWallpaperStore()
    @State private var screen: PhoneScreen = (UserDefaults.standard.string(forKey: "LCLockPin") ?? "").isEmpty ? .pin : .locked
    @State private var firstEntry = ""
    @State private var showPicker = false

    var body: some View {
        ZStack {
            PhoneWallpaperView(store: wallpaper)

            content
                .opacity(screen == .app ? 1 : 0)
                .allowsHitTesting(screen == .app)

            switch screen {
            case .locked:
                lockScreen
            case .pin:
                PhonePinView(title: pinTitle,
                             onSubmit: handlePin,
                             onCancel: savedPin.isEmpty ? nil : { screen = .locked })
            case .home:
                homeScreen
            case .settings:
                settingsScreen
            case .app:
                EmptyView()
            }

            if screen == .app || screen == .settings {
                homeBar
            }
        }
        .sheet(isPresented: $showPicker) {
            PhoneImagePicker { img in
                wallpaper.save(img)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active && !savedPin.isEmpty {
                screen = .locked
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            if !savedPin.isEmpty {
                screen = .locked
            }
        }
    }

    // MARK: Écran verrouillé

    private var lockScreen: some View {
        ZStack {
            Color.black.opacity(0.15).ignoresSafeArea()
            VStack(spacing: 6) {
                Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.title3.weight(.medium))
                Text(Date(), style: .time)
                    .font(.system(size: 84, weight: .semibold))
                Spacer()
                Text("Glisse vers le haut pour déverrouiller")
                    .font(.footnote)
                    .padding(.bottom, 30)
            }
            .foregroundColor(.white)
            .padding(.top, 80)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.height < -80 {
                    screen = .pin
                }
            }
        )
        .onLongPressGesture(minimumDuration: 0.8) {
            showPicker = true
        }
    }

    // MARK: Code

    private var pinTitle: String {
        if savedPin.isEmpty {
            return firstEntry.isEmpty ? "Crée ton code" : "Confirme ton code"
        }
        return "Entre ton code"
    }

    private func handlePin(_ code: String) -> Bool {
        if savedPin.isEmpty {
            if firstEntry.isEmpty {
                firstEntry = code
                return true
            } else if firstEntry == code {
                savedPin = code
                firstEntry = ""
                screen = .home
                return true
            } else {
                firstEntry = ""
                return false
            }
        }
        if code == savedPin {
            screen = .home
            return true
        }
        return false
    }

    // MARK: Accueil

    private var homeScreen: some View {
        ZStack {
            Color.black.opacity(0.2).ignoresSafeArea()
            VStack {
                HStack(alignment: .top, spacing: 28) {
                    appIcon(name: "LiveContainer", symbol: "shippingbox.fill", colors: [.blue, .cyan]) {
                        screen = .app
                    }
                    appIcon(name: "Réglages", symbol: "gearshape.fill", colors: [.gray, .black]) {
                        screen = .settings
                    }
                    Spacer()
                }
                .padding(.horizontal, 28)
                .padding(.top, 70)
                Spacer()
            }
        }
    }

    private func appIcon(name: String, symbol: String, colors: [Color], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 30))
                    .foregroundColor(.white)
                    .frame(width: 66, height: 66)
                    .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                Text(name)
                    .font(.caption)
                    .foregroundColor(.white)
            }
        }
    }

    // MARK: Réglages

    private var settingsScreen: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 0) {
                Text("Réglages")
                    .font(.headline)
                    .padding(.top, 20)
                    .padding(.bottom, 12)
                List {
                    Section(header: Text("Général")) {
                        HStack {
                            Text("Version d'iOS")
                            Spacer()
                            Text(UIDevice.current.systemVersion)
                                .foregroundColor(.secondary)
                        }
                        HStack {
                            Text("Appareil")
                            Spacer()
                            Text(UIDevice.current.model)
                                .foregroundColor(.secondary)
                        }
                    }
                    Section(header: Text("Personnalisation")) {
                        Button("Changer le fond d'écran") {
                            showPicker = true
                        }
                        Button("Changer le code") {
                            savedPin = ""
                            firstEntry = ""
                            screen = .pin
                        }
                    }
                    Section(header: Text("Bientôt")) {
                        Text("Installation d'IPA")
                            .foregroundColor(.secondary)
                        Text("Fond d'écran vidéo")
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.bottom, 30)
            }
        }
    }

    // MARK: Barre du bas

    private var homeBar: some View {
        VStack {
            Spacer()
            Capsule()
                .fill(Color.white.opacity(0.9))
                .frame(width: 140, height: 5)
                .shadow(radius: 2)
                .padding(.vertical, 12)
                .padding(.horizontal, 40)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 20).onEnded { value in
                        if value.translation.height < -40 {
                            screen = .home
                        }
                    }
                )
        }
    }
}

struct PhonePinView: View {
    let title: String
    let onSubmit: (String) -> Bool
    var onCancel: (() -> Void)? = nil

    @State private var input = ""
    @State private var wrong = false

    private let keys = [["1","2","3"],["4","5","6"],["7","8","9"],["","0","⌫"]]

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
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
                if let onCancel {
                    Button("Annuler", action: onCancel)
                        .foregroundColor(.white)
                        .padding(.top, 4)
                } else {
                    Spacer().frame(height: 28)
                }
                Spacer().frame(height: 24)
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
