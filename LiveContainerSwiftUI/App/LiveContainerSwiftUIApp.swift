//
//  LiveContainerSwiftUIApp.swift
//  LiveContainer
//
//  Created by s s on 2025/5/16.
//
import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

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
           PhoneToolsShell  {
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
    case locked, pin, home, app, running, settings, switcher
}

enum PhoneSheet: Int, Identifiable {
    case wallpaper, ipa
    var id: Int { rawValue }
}

struct PhoneHomeItem: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let colors: [Color]
    let removable: Bool
    let action: () -> Void
    var icon: UIImage? = nil
}

// MARK: - Fenêtres d'apps : remonter devant

@available(iOS 16.0, *)
func phoneRaiseWindowsHost() {
    let host = MultitaskDockManager.shared.windowHostingView
    guard let rootView = MultitaskDockManager.shared.keyWindow?.rootViewController?.view else { return }
    if host.window == nil {
        host.removeFromSuperview()
        host.frame = rootView.bounds
        rootView.addSubview(host)
    }
    var current: UIView? = host
    while let view = current, view !== rootView {
        view.layer.zPosition = 1000
        view.superview?.bringSubviewToFront(view)
        current = view.superview
    }
    // la barre doit rester au-dessus des fenêtres pour recevoir les touches
    PhoneBarManager.shared.raise()
}

@available(iOS 16.0, *)
func phoneShowWindow(_ app: DockAppModel) {
    phoneRaiseWindowsHost()
    _ = MultitaskDockManager.shared.bringMultitaskViewToFront(uuid: app.appUUID, from: nil)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
        phoneRaiseWindowsHost()
        app.view?.isHidden = false
        app.view?.alpha = 1
        app.view?.transform = .identity
        if let decorated = app.view?._viewDelegate() as? DecoratedAppSceneViewController,
           !decorated.isMaximized {
            _ = decorated.perform(NSSelectorFromString("maximizeWindow"))
        }
        PhoneBarManager.shared.raise()
    }
}

// MARK: - Barre du bas (UIKit, au-dessus de tout)

final class PhoneBarView: UIView {
    var onSwipe: ((CGFloat) -> Void)?
    private let capsule = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        capsule.backgroundColor = UIColor.white.withAlphaComponent(0.9).cgColor
        capsule.cornerRadius = 2.5
        capsule.shadowOpacity = 0.4
        capsule.shadowRadius = 2
        capsule.shadowOffset = .zero
        layer.addSublayer(capsule)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        capsule.frame = CGRect(x: (bounds.width - 140) / 2, y: bounds.height - 10, width: 140, height: 5)
        CATransaction.commit()
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        if gesture.state == .ended {
            let up = -gesture.translation(in: self).y
            if up > 40 {
                onSwipe?(up)
            }
        }
    }

    @objc private func handleTap() {
        onSwipe?(41)
    }
}

final class PhoneBarManager {
    static let shared = PhoneBarManager()
    private var bar: PhoneBarView?

    private func rootView() -> UIView? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
        return window?.rootViewController?.view
    }

    func show(onSwipe: @escaping (CGFloat) -> Void) {
        guard let root = rootView() else { return }
        let bar = self.bar ?? PhoneBarView(frame: .zero)
        self.bar = bar
        bar.onSwipe = onSwipe
        if bar.superview !== root {
            root.addSubview(bar)
        }
        let width: CGFloat = 220
        let height: CGFloat = 70
        bar.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin]
        bar.frame = CGRect(x: (root.bounds.width - width) / 2,
                           y: root.bounds.height - height,
                           width: width,
                           height: height)
        bar.layer.zPosition = 3000
        bar.isHidden = false
        root.bringSubviewToFront(bar)
    }

    func raise() {
        guard let bar, !bar.isHidden, let parent = bar.superview else { return }
        if parent.subviews.last !== bar {
            parent.bringSubviewToFront(bar)
        }
    }

    func hide() {
        bar?.isHidden = true
    }
}

final class PhoneWallpaperStore: ObservableObject {
    @Published var image: UIImage?
    @Published var videoURL: URL?
    @Published var videoVersion = UUID()

    private let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var imageFileURL: URL { docs.appendingPathComponent("lc_wallpaper.jpg") }
    private var videoFileURL: URL { docs.appendingPathComponent("lc_wallpaper_video.mov") }

    init() {
        image = UIImage(contentsOfFile: imageFileURL.path)
        if FileManager.default.fileExists(atPath: videoFileURL.path) {
            videoURL = videoFileURL
        }
    }

    func saveImage(_ newImage: UIImage) {
        let small = Self.downscale(newImage, maxSide: 1600)
        if let data = small.jpegData(compressionQuality: 0.85) {
            try? data.write(to: imageFileURL)
        }
        try? FileManager.default.removeItem(at: videoFileURL)
        videoURL = nil
        image = small
    }

    func saveVideo(from source: URL) {
        try? FileManager.default.removeItem(at: videoFileURL)
        do {
            try FileManager.default.copyItem(at: source, to: videoFileURL)
            videoURL = videoFileURL
            videoVersion = UUID()
        } catch {
            NSLog("[LC] wallpaper video error:\(error)")
        }
    }

    private static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return image }
        let ratio = maxSide / longest
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

final class PhoneLoopingPlayerView: UIView {
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    private var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    init(url: URL) {
        super.init(frame: .zero)
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        let item = AVPlayerItem(url: url)
        looper = AVPlayerLooper(player: player, templateItem: item)
        player.isMuted = true
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
        player.play()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

struct PhoneVideoView: UIViewRepresentable {
    let url: URL
    let playing: Bool

    func makeUIView(context: Context) -> PhoneLoopingPlayerView {
        PhoneLoopingPlayerView(url: url)
    }

    func updateUIView(_ uiView: PhoneLoopingPlayerView, context: Context) {
        if playing {
            uiView.player.play()
        } else {
            uiView.player.pause()
        }
    }
}

struct PhoneWallpaperView: View {
    @ObservedObject var store: PhoneWallpaperStore
    let playing: Bool

    var body: some View {
        GeometryReader { geo in
            if let url = store.videoURL {
                PhoneVideoView(url: url, playing: playing)
                    .id(store.videoVersion)
                    .frame(width: geo.size.width, height: geo.size.height)
            } else if let img = store.image {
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

struct PhoneMediaPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    let onVideo: (URL) -> Void
    @Environment(\.presentationMode) private var presentationMode

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.mediaTypes = ["public.image", "public.movie"]
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: PhoneMediaPicker
        init(_ parent: PhoneMediaPicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let videoURL = info[.mediaURL] as? URL {
                parent.onVideo(videoURL)
            } else if let img = info[.originalImage] as? UIImage {
                parent.onImage(img)
            }
            parent.presentationMode.wrappedValue.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.presentationMode.wrappedValue.dismiss()
        }
    }
}

struct PhoneIPAPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        var types: [UTType] = [UTType(filenameExtension: "ipa"), UTType(filenameExtension: "tipa")].compactMap { $0 }
        types.append(.data)
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: PhoneIPAPicker
        init(_ parent: PhoneIPAPicker) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first {
                parent.onPick(url)
            }
        }
    }
}

struct PhoneIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct PhoneShell<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("LCLockPin") private var savedPin = ""
    @AppStorage("LCShowLCIcon") private var showLCIcon = true
    @StateObject private var wallpaper = PhoneWallpaperStore()
    @ObservedObject private var lcModel = DataManager.shared.model
    @State private var screen: PhoneScreen = (UserDefaults.standard.string(forKey: "LCLockPin") ?? "").isEmpty ? .pin : .locked
    @State private var firstEntry = ""
    @State private var activeSheet: PhoneSheet?
    @State private var launchDate = Date()
    @State private var sawApp = false

    private let ticker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var showWallpaper: Bool {
        wallpaper.videoURL == nil || (screen != .app && screen != .running)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if showWallpaper {
                PhoneWallpaperView(store: wallpaper,
                                   playing: scenePhase == .active)
            }

            content
                .opacity(screen == .app ? 1 : 0)
                .allowsHitTesting(screen == .app)

            switch screen {
            case .locked:
                lockScreen
                    .transition(.move(edge: .top).combined(with: .opacity))
            case .pin:
                PhonePinView(title: pinTitle,
                             onSubmit: handlePin,
                             onCancel: savedPin.isEmpty ? nil : { screen = .locked })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            case .home:
                homeScreen
                    .transition(.scale(scale: 1.08).combined(with: .opacity))
            case .settings:
                settingsScreen
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .switcher:
                PhoneSwitcherView(onBack: {
                    if #available(iOS 16.0, *), let last = MultitaskDockManager.shared.apps.last {
                        phoneShowWindow(last)
                    }
                    screen = .running
                }, onOpen: {
                    screen = .running
                })
                .transition(.opacity)
            case .app, .running:
                EmptyView()
            }

            if screen == .settings {
                homeBar
                    .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.88), value: screen)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .wallpaper:
                PhoneMediaPicker(
                    onImage: { img in wallpaper.saveImage(img) },
                    onVideo: { url in wallpaper.saveVideo(from: url) }
                )
            case .ipa:
                PhoneIPAPicker { url in
                    DataManager.shared.model.appRequest = .install(url)
                    screen = .app
                    activeSheet = nil
                }
            }
        }
        .onChange(of: screen) { newScreen in
            updatePhoneBar(for: newScreen)
            if newScreen == .home {
                sawApp = false
            }
            guard #available(iOS 16.0, *) else { return }
            guard MultitaskManager.isMultitasking() else { return }
            if newScreen == .app || newScreen == .running {
                MultitaskDockManager.shared.showDock()
            } else {
                MultitaskDockManager.shared.minimizeAllWindows()
                MultitaskDockManager.shared.hideDock()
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
        .onReceive(ticker) { _ in
            checkRunningApps()
        }
    }

    // MARK: Surveillance des apps ouvertes

    private func checkRunningApps() {
        if screen == .app || screen == .running || screen == .switcher {
            PhoneBarManager.shared.raise()
        }
        if screen == .app {
            sawApp = false
            return
        }
        guard screen == .running || screen == .switcher else { return }
        guard #available(iOS 16.0, *) else { return }
        let count = MultitaskDockManager.shared.apps.count
        if count > 0 {
            sawApp = true
            return
        }
        if sawApp {
            sawApp = false
            screen = .home
        } else if screen == .running && Date().timeIntervalSince(launchDate) > 15 {
            screen = .home
        }
    }

    // MARK: Barre du bas (écrans app)

    private func updatePhoneBar(for newScreen: PhoneScreen) {
        if newScreen == .app || newScreen == .running {
            PhoneBarManager.shared.show { up in
                DispatchQueue.main.async {
                    screen = up > 140 ? .home : .switcher
                }
            }
        } else if newScreen == .switcher {
            PhoneBarManager.shared.show { _ in
                DispatchQueue.main.async {
                    screen = .home
                }
            }
        } else {
            PhoneBarManager.shared.hide()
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
            activeSheet = .wallpaper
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

    private func launch(_ app: LCAppModel) {
        // LiveContainer ouvre les fenêtres en grand si ce réglage est actif
        UserDefaults.standard.set(true, forKey: "LCLaunchMultitaskMaximized")
        LCUtils.appGroupUserDefault.set(true, forKey: "LCLaunchMultitaskMaximized")
        UserDefaults.lcShared().set(true, forKey: "LCLaunchMultitaskMaximized")
        launchDate = Date()
        sawApp = false
        screen = .running
        Task { @MainActor in
            do {
                try await app.runApp(multitask: true, containerFolderName: nil)
            } catch {
                NSLog("[LC] launch error:\(error)")
            }
            if #available(iOS 16.0, *) {
                await bringToFront(app)
            }
        }
    }

    @available(iOS 16.0, *)
    @MainActor
    private func bringToFront(_ app: LCAppModel) async {
        let name = app.appInfo.displayName()
        for _ in 0..<40 {
            phoneRaiseWindowsHost()
            if let running = MultitaskDockManager.shared.apps.first(where: { $0.appName == name }) {
                _ = MultitaskDockManager.shared.bringMultitaskViewToFront(uuid: running.appUUID, from: nil)
                try? await Task.sleep(nanoseconds: 500_000_000)
                phoneRaiseWindowsHost()
                running.view?.isHidden = false
                running.view?.alpha = 1
                if let decorated = running.view?._viewDelegate() as? DecoratedAppSceneViewController,
                   !decorated.isMaximized {
                    _ = decorated.perform(NSSelectorFromString("maximizeWindow"))
                }
                return
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
    }

    private var homeItems: [PhoneHomeItem] {
        var items: [PhoneHomeItem] = []
        if showLCIcon {
            items.append(PhoneHomeItem(id: "lc",
                                       name: "LiveContainer",
                                       symbol: "shippingbox.fill",
                                       colors: [.blue, .cyan],
                                       removable: true,
                                       action: { screen = .app }))
        }
        items.append(PhoneHomeItem(id: "settings",
                                   name: "Réglages",
                                   symbol: "gearshape.fill",
                                   colors: [.gray, .black],
                                   removable: false,
                                   action: { screen = .settings }))
        for app in lcModel.apps {
            let icon: UIImage? = app.appInfo.iconIsDarkIcon(false)
            items.append(PhoneHomeItem(id: app.appInfo.relativeBundlePath ?? UUID().uuidString,
                                       name: app.appInfo.displayName() ?? "App",
                                       symbol: "app.fill",
                                       colors: [.gray, .black],
                                       removable: false,
                                       action: { launch(app) },
                                       icon: icon))
        }
        return items
    }

    private var homePages: [[PhoneHomeItem]] {
        let items = homeItems
        let perPage = 20
        return stride(from: 0, to: items.count, by: perPage).map { start in
            Array(items[start..<min(start + perPage, items.count)])
        }
    }

    private var homeScreen: some View {
        ZStack {
            Color.black.opacity(0.2).ignoresSafeArea()
            TabView {
                ForEach(homePages.indices, id: \.self) { index in
                    VStack {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4),
                                  spacing: 24) {
                            ForEach(homePages[index]) { item in
                                appIcon(item)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 70)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: homePages.count > 1 ? .always : .never))
        }
    }

    private func appIcon(_ item: PhoneHomeItem) -> some View {
        Button(action: item.action) {
            VStack(spacing: 6) {
                if let icon = item.icon {
                    Image(uiImage: icon)
                        .resizable()
                        .frame(width: 66, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                } else {
                    Image(systemName: item.symbol)
                        .font(.system(size: 30))
                        .foregroundColor(.white)
                        .frame(width: 66, height: 66)
                        .background(LinearGradient(colors: item.colors, startPoint: .top, endPoint: .bottom))
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                Text(item.name)
                    .font(.caption)
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PhoneIconButtonStyle())
        .contextMenu {
            if item.removable {
                Button(role: .destructive) {
                    showLCIcon = false
                } label: {
                    Label("Retirer de l'écran d'accueil", systemImage: "minus.circle")
                }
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
                    Section(header: Text("Apps")) {
                        Button("Installer un IPA") {
                            activeSheet = .ipa
                        }
                    }
                    Section(header: Text("Écran d'accueil")) {
                        Toggle("Afficher LiveContainer", isOn: $showLCIcon)
                    }
                    Section(header: Text("Personnalisation")) {
                        Button("Changer le fond d'écran (photo ou vidéo)") {
                            activeSheet = .wallpaper
                        }
                        Button("Changer le code") {
                            savedPin = ""
                            firstEntry = ""
                            screen = .pin
                        }
                    }
                    PhoneToolsSection()
                    Section(header: Text("Bientôt")) {
                        Text("Mise en pause des apps")
                            .foregroundColor(.secondary)
                        Text("Autoclicker")
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.bottom, 30)
            }
        }
    }

    // MARK: Barre du bas (Réglages)

    private var homeBar: some View {
        GeometryReader { geo in
            VStack {
                Spacer()
                Capsule()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 140, height: 5)
                    .shadow(radius: 2)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 40)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 20).onEnded { value in
                            if -value.translation.height > 40 {
                                screen = .home
                            }
                        }
                    )
                    .offset(y: geo.safeAreaInsets.bottom + 2)
            }
        }
    }
}

// MARK: - Sélecteur d'apps

struct PhoneSwitcherView: View {
    let onBack: () -> Void
    let onOpen: () -> Void

    @State private var apps: [DockAppModel] = []

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Apps ouvertes")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.top, 60)

                if apps.isEmpty {
                    Spacer()
                    Text("Aucune app ouverte en fenêtre")
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                } else {
                    Spacer()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(apps) { app in
                                card(app)
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                    Spacer()
                    Button {
                        for app in apps {
                            close(app)
                        }
                    } label: {
                        Text("Tout fermer")
                            .foregroundColor(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(Color.red.opacity(0.85)))
                    }
                }

                Button(action: onBack) {
                    Text("Retour")
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                }
                .padding(.bottom, 80)
            }
        }
        .onAppear(perform: refresh)
        .onReceive(ticker) { _ in
            refresh()
        }
    }

    private func card(_ app: DockAppModel) -> some View {
        VStack(spacing: 10) {
            Button {
                open(app)
            } label: {
                VStack(spacing: 8) {
                    if let icon = app.appInfo?.iconIsDarkIcon(false) {
                        Image(uiImage: icon)
                            .resizable()
                            .frame(width: 80, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.gray.opacity(0.4))
                            .frame(width: 80, height: 80)
                    }
                    Text(app.appName)
                        .font(.caption)
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .frame(width: 100)
                }
            }
            .buttonStyle(PhoneIconButtonStyle())
            Button {
                close(app)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white.opacity(0.9))
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.12))
        )
    }

    private func refresh() {
        if #available(iOS 16.0, *), MultitaskManager.isMultitasking() {
            apps = MultitaskDockManager.shared.apps
        } else {
            apps = []
        }
    }

    private func open(_ app: DockAppModel) {
        if #available(iOS 16.0, *) {
            phoneShowWindow(app)
        }
        onOpen()
    }

    private func close(_ app: DockAppModel) {
        if #available(iOS 16.0, *) {
            if let decorated = app.view?._viewDelegate() as? DecoratedAppSceneViewController {
                decorated.appSceneVC.terminate()
            }
            MultitaskDockManager.shared.removeRunningApp(app.appUUID)
        }
        apps.removeAll { $0.appUUID == app.appUUID }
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
            .buttonStyle(PhoneIconButtonStyle())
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
