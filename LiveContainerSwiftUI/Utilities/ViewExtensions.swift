//
//  ViewExtensions.swift
//  LiveContainer
//
//  Created by s s on 2026/3/20.
//

import SwiftUI
import UniformTypeIdentifiers
import LocalAuthentication
import SafariServices
import Security
import Combine

struct SafariView: UIViewControllerRepresentable {
    let url: Binding<URL>
    func makeUIViewController(context: UIViewControllerRepresentableContext<Self>) -> SFSafariViewController {
        return SFSafariViewController(url: url.wrappedValue)
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: UIViewControllerRepresentableContext<SafariView>) {
        
    }
}

// https://stackoverflow.com/questions/56726663/how-to-add-a-textfield-to-alert-in-swiftui
extension View {

    public func textFieldAlert(
        isPresented: Binding<Bool>,
        title: String,
        text: Binding<String>,
        placeholder: String = "",
        action: @escaping (String?) -> Void,
        actionCancel: @escaping (String?) -> Void
    ) -> some View {
        self.modifier(TextFieldAlertModifier(isPresented: isPresented, title: title, text: text, placeholder: placeholder, action: action, actionCancel: actionCancel))
    }
    
    public func betterFileImporter(
        isPresented: Binding<Bool>,
        types : [UTType],
        multiple : Bool = false,
        callback: @escaping ([URL]) -> (),
        onDismiss: @escaping () -> Void
    ) -> some View {
        self.modifier(DocModifier(isPresented: isPresented, types: types, multiple: multiple, callback: callback, onDismiss: onDismiss))
    }
    
    func onBackground(_ f: @escaping () -> Void) -> some View {
        self.onReceive(
            NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification),
            perform: { _ in f() }
        )
    }
    
    func onForeground(_ f: @escaping () -> Void) -> some View {
        self.onReceive(
            NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification),
            perform: { _ in f() }
        )
    }
    
    func rainbow() -> some View {
        self.modifier(RainbowAnimation())
    }
    
    func navigationBarProgressBar(show: Binding<Bool>, progress: Binding<Float>) -> some View {
        self.modifier(NavigationBarProgressModifier(show: show, progress: progress))
    }
    
    func modifier<ModifiedContent: View>(@ViewBuilder body: (_ content: Self) -> ModifiedContent
    ) -> ModifiedContent {
        body(self)
    }
}

public struct DocModifier: ViewModifier {
    @EnvironmentObject var sceneDelegate: SceneDelegate
    @State private var docController: UIDocumentPickerViewController?
    @State private var delegate : UIDocumentPickerDelegate
    
    @Binding var isPresented: Bool

    var callback: ([URL]) -> ()
    private let onDismiss: () -> Void
    private let types : [UTType]
    private let multiple : Bool
    
    init(isPresented : Binding<Bool>, types : [UTType], multiple : Bool, callback: @escaping ([URL]) -> (), onDismiss: @escaping () -> Void) {
        self.callback = callback
        self.onDismiss = onDismiss
        self.types = types
        self.multiple = multiple
        self.delegate = Coordinator(callback: callback, onDismiss: onDismiss)
        self._isPresented = isPresented
    }

    public func body(content: Content) -> some View {
        content.onChange(of: isPresented) { isPresented in
            if isPresented, docController == nil {
                let controller = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
                controller.allowsMultipleSelection = multiple
                controller.delegate = delegate
                self.docController = controller
                sceneDelegate.window?.rootViewController?.present(controller, animated: true)
            } else if !isPresented, let docController = docController {
                docController.dismiss(animated: true)
                self.docController = nil
            }
        }
    }

    private func shutdown() {
        isPresented = false
        docController = nil
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        var callback: ([URL]) -> ()
        private let onDismiss: () -> Void
        
        init(callback: @escaping ([URL]) -> Void, onDismiss: @escaping () -> Void) {
            self.callback = callback
            self.onDismiss = onDismiss
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            callback(urls)
            onDismiss()
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onDismiss()
        }
    }

}

public struct TextFieldAlertModifier: ViewModifier {
    @EnvironmentObject var sceneDelegate: SceneDelegate
    @State private var alertController: UIAlertController?

    @Binding var isPresented: Bool

    let title: String
    let text: Binding<String>
    let placeholder: String
    let action: (String?) -> Void
    let actionCancel: (String?) -> Void

    public func body(content: Content) -> some View {
        content.onChange(of: isPresented) { isPresented in
            if isPresented, alertController == nil {
                let alertController = makeAlertController()
                self.alertController = alertController
                sceneDelegate.window?.rootViewController?.present(alertController, animated: true)
            } else if !isPresented, let alertController = alertController {
                alertController.dismiss(animated: true)
                self.alertController = nil
            }
        }
    }

    private func makeAlertController() -> UIAlertController {
        let controller = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        controller.addTextField {
            $0.placeholder = self.placeholder
            $0.text = self.text.wrappedValue
            $0.clearButtonMode = .always
        }
        controller.addAction(UIAlertAction(title: "lc.common.cancel".loc, style: .cancel) { _ in
            self.actionCancel(nil)
            shutdown()
        })
        controller.addAction(UIAlertAction(title: "lc.common.ok".loc, style: .default) { _ in
            self.action(controller.textFields?.first?.text)
            shutdown()
        })
        return controller
    }

    private func shutdown() {
        isPresented = false
        alertController = nil
    }

}

extension UINavigationBar {
    func attachProgressView(_ progressView: UIProgressView) {
        // The bar itself also includes the large title and stacked search field.
        let buttonRow = subviews.first {
            let name = NSStringFromClass($0.classForCoder)
            return name == "_UINavigationBarContentView" || name == "UIKit.NavigationBarContentView"
        } ?? self
        guard progressView.superview !== buttonRow else { return }
        progressView.translatesAutoresizingMaskIntoConstraints = false
        buttonRow.addSubview(progressView)
        NSLayoutConstraint.activate([
            progressView.leadingAnchor.constraint(equalTo: buttonRow.leadingAnchor),
            progressView.trailingAnchor.constraint(equalTo: buttonRow.trailingAnchor),
            progressView.bottomAnchor.constraint(equalTo: buttonRow.bottomAnchor)
        ])
    }
}

struct NavigationBarProgressModifier: ViewModifier {
    @Binding var show: Bool
    @Binding var progress: Float

    func body(content: Content) -> some View {
        content
            .background(NavigationBarProgressView(show: $show, progress: $progress))
    }
}

private struct NavigationBarProgressView: UIViewControllerRepresentable {
    @Binding var show: Bool
    @Binding var progress: Float

    func makeUIViewController(context: Context) -> ProgressInjectorViewController {
        ProgressInjectorViewController(progress: progress)
    }

    func updateUIViewController(_ uiViewController: ProgressInjectorViewController, context: Context) {
        uiViewController.updateProgress(!show, progress)
    }

    class ProgressInjectorViewController: UIViewController {
        private var progressView: UIProgressView?

        init(progress: Float) {
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            injectProgressView()
        }

        func updateProgress(_ hidden: Bool, _ progress: Float) {
            progressView?.setProgress(progress, animated: false)
            progressView?.isHidden = hidden
        }

        private func injectProgressView() {
            guard let navigationBar = self.navigationController?.navigationBar, progressView == nil else { return }

            let barProgress = UIProgressView(progressViewStyle: .bar)
            navigationBar.attachProgressView(barProgress)
            self.progressView = barProgress
        }

    }
}

// https://kieranb662.github.io/blog/2020/04/15/Rainbow
struct RainbowAnimation: ViewModifier {
    // 1
    @State var isOn: Bool = false
    let hueColors = stride(from: 0, to: 1, by: 0.01).map {
        Color(hue: $0, saturation: 1, brightness: 1)
    }
    // 2
    var duration: Double = 4
    var animation: Animation {
        Animation
            .linear(duration: duration)
            .repeatForever(autoreverses: false)
    }

    func body(content: Content) -> some View {
    // 3
        let gradient = LinearGradient(gradient: Gradient(colors: hueColors+hueColors), startPoint: .leading, endPoint: .trailing)
        return content.overlay(GeometryReader { proxy in
            ZStack {
                gradient
    // 4
                    .frame(width: 2*proxy.size.width)
    // 5
                    .offset(x: self.isOn ? -proxy.size.width : 0)
            }
        })
    // 6
        .onAppear {
            withAnimation(self.animation) {
                self.isOn = true
            }
        }
        .mask(content)
    }
}

struct BasicButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

struct ActivityViewController: UIViewControllerRepresentable {
    var activityItems: [Any]
    var applicationActivities: [UIActivity]? = nil

    func makeUIViewController(context: UIViewControllerRepresentableContext<ActivityViewController>) -> UIActivityViewController {
        return UIActivityViewController(activityItems: activityItems, applicationActivities: applicationActivities)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: UIViewControllerRepresentableContext<ActivityViewController>) {}
}

private class SizedHostingController<Content: View>: UIHostingController<Content> {
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        let size = sizeThatFits(in: UIView.layoutFittingCompressedSize)
        if preferredContentSize != size {
            preferredContentSize = size
        }
    }
}

struct IconImageView: View {
    var icon: UIImage
    
    var body: some View {
        GeometryReader { g in
            Image(uiImage: icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: g.size.width*0.2667))
        }
    }
}


extension UIViewController {
    func presentConfirmation(
        title: String,
        message: String,
        confirmTitle: String,
        cancelTitle: String
    ) async -> Bool? {
        guard viewIfLoaded?.window != nil, presentedViewController == nil else {
            return nil
        }

        return await withUnsafeContinuation { continuation in
            let finishConfirmation =  { (result: Bool?, alert: UIAlertController?) in
                alert?.dismiss(animated: true) {
                    continuation.resume(returning: result)
                }
            }
            
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: confirmTitle, style: .destructive) { [weak alert] _ in
                finishConfirmation(true, alert)
            })
            alert.addAction(UIAlertAction(title: cancelTitle, style: .cancel) { [weak alert] _ in
                finishConfirmation(false, alert)
            })
            present(alert, animated: true)
        }
    }

    func showError(_ message: String) {
        guard viewIfLoaded?.window != nil else {
            return
        }

        let presentError = { [weak self] in
            guard let self else {
                return
            }
            let alert = UIAlertController(title: "lc.common.error".loc, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "lc.common.ok".loc, style: .default))
            alert.addAction(UIAlertAction(title: "lc.common.copy".loc, style: .default) { _ in
                UIPasteboard.general.string = message
            })
            self.present(alert, animated: true)
        }

        if let presentedViewController {
            presentedViewController.dismiss(animated: true, completion: presentError)
        } else {
            presentError()
        }
    }
}

// TabView can recreate its representables. Keep each controller alive for this window's lifetime.
@MainActor
final class LCTabControllerStore: ObservableObject {
    private var controllers: [String: UIViewController] = [:]

    func controller(for item: LCUITweakTabBarItem) -> UIViewController {
        if let controller = controllers[item.tag] {
            return controller
        }
        let controller = item.vcBuilder()
        controllers[item.tag] = controller
        return controller
    }
}

struct LCTabBarItemView: UIViewControllerRepresentable {
    let item: LCUITweakTabBarItem
    let controllers: LCTabControllerStore

    func makeUIViewController(context: Context) -> UIViewController {
        controllers.controller(for: item)
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
// MARK: - Outils du faux iPhone (rafraîchir, pause des apps)

import SwiftUI
import UIKit

final class PhoneTools: NSObject, ObservableObject {
    static let shared = PhoneTools()

    @Published var token = UUID()
    @Published var pausedNames: Set<String>

    private var timer: Timer?
    private var pausedState: [String: Bool] = [:]
    private var gestureInstalled = false

    private override init() {
        pausedNames = Set(UserDefaults.standard.stringArray(forKey: "LCPausedApps") ?? [])
        super.init()
    }

    // MARK: Démarrage

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func tick() {
        installGestureIfNeeded()
        if #available(iOS 16.0, *) {
            applyPause()
        }
    }

    // MARK: Rafraîchir

    func refreshUI() {
        PhoneBarManager.shared.hide()
        token = UUID()
    }

    func resetAll() {
        if #available(iOS 16.0, *) {
            let list = MultitaskDockManager.shared.apps
            for app in list {
                if let decorated = app.view?._viewDelegate() as? DecoratedAppSceneViewController {
                    decorated.appSceneVC.terminate()
                }
                MultitaskDockManager.shared.removeRunningApp(app.appUUID)
            }
            MultitaskDockManager.shared.hideDock()
        }
        pausedState.removeAll()
        refreshUI()
    }

    func restartApp() {
        exit(0)
    }

    private func installGestureIfNeeded() {
        guard !gestureInstalled else { return }
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return }
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handleRefreshGesture(_:)))
        press.numberOfTouchesRequired = 3
        press.minimumPressDuration = 1.0
        press.cancelsTouchesInView = false
        press.delaysTouchesBegan = false
        press.delaysTouchesEnded = false
        window.addGestureRecognizer(press)
        gestureInstalled = true
    }

    @objc private func handleRefreshGesture(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began {
            refreshUI()
        }
    }

    // MARK: Pause en arrière-plan

    func setPaused(_ name: String, _ paused: Bool) {
        if paused {
            pausedNames.insert(name)
        } else {
            pausedNames.remove(name)
        }
        UserDefaults.standard.set(Array(pausedNames), forKey: "LCPausedApps")
    }

    @available(iOS 16.0, *)
    private func applyPause() {
        let apps = MultitaskDockManager.shared.apps
        let alive = Set(apps.map { $0.appUUID })
        pausedState = pausedState.filter { alive.contains($0.key) }
        for app in apps {
            guard let view = app.view else { continue }
            let visible = !view.isHidden && view.alpha > 0.1
            let shouldPause = !visible && pausedNames.contains(app.appName)
            if (pausedState[app.appUUID] ?? false) == shouldPause { continue }
            pausedState[app.appUUID] = shouldPause
          applyForeground(!shouldPause, for: view)
        }
    }
    private var frozenPids = Set<Int32>()

    @available(iOS 16.0, *)
    private func applyForeground(_ foreground: Bool, for view: UIView) {
        guard let decorated = view._viewDelegate() as? DecoratedAppSceneViewController else { return }
        let vc: AppSceneViewController = decorated.appSceneVC
        let pid = vc.pid
        if foreground {
            frozenPids.remove(pid)
            sendSignal(SIGCONT, to: vc)
            setSceneForeground(true, vc)
        } else {
            setSceneForeground(false, vc)
            frozenPids.insert(pid)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self = self, self.frozenPids.contains(pid) else { return }
                self.sendSignal(SIGSTOP, to: vc)
            }
        }
    }

    @available(iOS 16.0, *)
   private func setSceneForeground(_ foreground: Bool, _ vc: AppSceneViewController) {
    guard vc.presenter != nil else { return }
    let block: @convention(block) (AnyObject) -> Void = { settings in
        (settings as? NSObject)?.setValue(foreground, forKey: "foreground")
    }
    let sceneObject = vc.presenter.scene as AnyObject
    _ = sceneObject.perform(
        NSSelectorFromString("updateSettingsWithBlock:"),
        with: unsafeBitCast(block, to: AnyObject.self)
    )
}

    // Même appel que le bouton "fermer" de LiveContainer (_kill:), avec un autre signal
    @available(iOS 16.0, *)
    private func sendSignal(_ signal: Int32, to vc: AppSceneViewController) {
        guard let ext = vc.value(forKey: "extension") as? NSObject else { return }
        let sel = NSSelectorFromString("_kill:")
        guard ext.responds(to: sel), let imp = ext.method(for: sel) else { return }
        typealias KillFunction = @convention(c) (AnyObject, Selector, Int32) -> Void
        let function = unsafeBitCast(imp, to: KillFunction.self)
        function(ext, sel, signal)
    }
        private var pausedPids = Set<Int32>()

    @available(iOS 16.0, *)
    private func setForeground(_ foreground: Bool, for view: UIView) {
        guard let decorated = view._viewDelegate() as? DecoratedAppSceneViewController else { return }
        let pid = decorated.appSceneVC.pid
        if !foreground {
            decorated.appSceneVC.updateSettings { settings in
                guard let settings else { return }
                settings.setValue(false, forKey: "foreground")
            }
            if pid > 0 {
                pausedPids.insert(pid)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    if self?.pausedPids.contains(pid) == true {
                        _ = kill(pid, SIGSTOP)
                    }
                }
            }
        } else {
            if pid > 0 {
                pausedPids.remove(pid)
                _ = kill(pid, SIGCONT)
            }
            decorated.appSceneVC.updateSettings { settings in
                guard let settings else { return }
                settings.setValue(true, forKey: "foreground")
            }
        }
    }
}

// Enveloppe l'écran principal : démarre les outils et permet de tout reconstruire
struct PhoneToolsShell<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    @ObservedObject private var tools = PhoneTools.shared

    var body: some View {
        PhoneShell { content }
            .id(tools.token)
            .onAppear { tools.start() }
    }
}

// Sections ajoutées dans l'app Réglages
struct PhoneToolsSection: View {
    @ObservedObject private var tools = PhoneTools.shared
    @ObservedObject private var lcModel = DataManager.shared.model
    @State private var askReset = false
    @State private var askRestart = false

    var body: some View {
        Section(header: Text("Rafraîchir"),
                footer: Text("Si l'écran est bloqué : appui long avec 3 doigts pendant 1 seconde.")) {
            Button("Rafraîchir l'écran") {
                tools.refreshUI()
            }
            Button("Fermer toutes les apps et rafraîchir") {
                askReset = true
            }
            .alert("Fermer toutes les apps ?", isPresented: $askReset) {
                Button("Fermer", role: .destructive) { tools.resetAll() }
                Button("Annuler", role: .cancel) {}
            }
            Button("Redémarrer LiveContainer") {
                askRestart = true
            }
            .alert("Redémarrer LiveContainer ?", isPresented: $askRestart) {
                Button("Redémarrer", role: .destructive) { tools.restartApp() }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("L'app se ferme, tu devras la rouvrir toi-même.")
            }
        }
        Section(header: Text("Pause en arrière-plan"),
                footer: Text("Une app cochée est mise en pause quand elle est réduite (accueil, sélecteur).")) {
            ForEach(Array(lcModel.apps.enumerated()), id: \.offset) { _, app in
                let name = app.appInfo.displayName() ?? "App"
                Toggle(name, isOn: Binding(
                    get: { tools.pausedNames.contains(name) },
                    set: { tools.setPaused(name, $0) }
                ))
            }
        }
    }
}
// MARK: - Widgets mini iPhone
struct PhoneWidgetCard<Content: View>: View {
    let cols: Int
    let rows: Int
    let cell: CGFloat
    let spacing: CGFloat
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(width: cell * CGFloat(cols) + spacing * CGFloat(cols - 1),
                   height: cell * CGFloat(rows) + spacing * CGFloat(rows - 1))
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// 2x2 : horloge
struct PhoneClockWidget: View {
    let cell: CGFloat
    let spacing: CGFloat

    var body: some View {
        PhoneWidgetCard(cols: 2, rows: 2, cell: cell, spacing: spacing) {
            TimelineView(.periodic(from: Date(), by: 1)) { ctx in
                VStack(spacing: 4) {
                    Text(Self.time(ctx.date))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                    Text(Self.day(ctx.date))
                        .font(.system(size: 13, weight: .medium))
                        .opacity(0.8)
                }
                .foregroundColor(.white)
            }
        }
    }

    static func time(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d)
    }
    static func day(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "EEEE d MMM"; return f.string(from: d)
    }
}

// 2x2 : batterie
struct PhoneBatteryWidget: View {
    let cell: CGFloat
    let spacing: CGFloat
    @State private var level: Int = 0

    var body: some View {
        PhoneWidgetCard(cols: 2, rows: 2, cell: cell, spacing: spacing) {
            VStack(spacing: 6) {
                Image(systemName: "battery.100")
                    .font(.system(size: 30))
                Text("\(level)%")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
            }
            .foregroundColor(.white)
        }
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            level = Int(max(UIDevice.current.batteryLevel, 0) * 100)
        }
    }
}

// 4x2 : infos
struct PhoneInfoWidget: View {
    let cell: CGFloat
    let spacing: CGFloat
    let appCount: Int

    var body: some View {
        PhoneWidgetCard(cols: 4, rows: 2, cell: cell, spacing: spacing) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Mon mini iPhone")
                        .font(.system(size: 22, weight: .bold))
                    Text("\(appCount) apps installées")
                        .font(.system(size: 14))
                        .opacity(0.8)
                    Text("iOS \(UIDevice.current.systemVersion)")
                        .font(.system(size: 14))
                        .opacity(0.8)
                }
                Spacer()
            }
            .padding(20)
            .foregroundColor(.white)
        }
    }
}

// Les 3 widgets rangés ensemble
struct PhoneWidgetsSection: View {
    let cell: CGFloat
    let spacing: CGFloat
    let appCount: Int

    var body: some View {
        VStack(spacing: spacing) {
            HStack(spacing: spacing) {
                PhoneClockWidget(cell: cell, spacing: spacing)
                PhoneBatteryWidget(cell: cell, spacing: spacing)
            }
            PhoneInfoWidget(cell: cell, spacing: spacing, appCount: appCount)
        }
    }
}
