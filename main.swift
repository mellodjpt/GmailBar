import Cocoa
import WebKit
import UserNotifications
import ServiceManagement

// Verificação em segundo plano: pedido leve ao feed Atom do Gmail (não carrega a página toda).
let feedCheckIntervalSeconds: TimeInterval = 5

private let gmailInboxURL = URL(string: "https://mail.google.com/mail/u/0/")!
private let gmailFeedURL = URL(string: "https://mail.google.com/mail/feed/atom/")!
// Garante que o Gmail reconhece o motor como um browser atual (evita o aviso de "navegador não suportado").
private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
    var statusItem: NSStatusItem!
    var mailWindow: NSWindow!
    var webView: WKWebView?
    var feedCheckTimer: Timer?
    var lastUnreadCount = 0
    var hasInitializedUnreadCount = false
    var backgroundActivityToken: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        preventAppNap()
        setupNotifications()
        setupStatusItem()
        setupWindow()
        setupFeedChecker()
        registerLoginItem()
    }

    private func preventAppNap() {
        // Sem isto, o macOS acaba por suspender/atrasar os temporizadores da app ao fim de uns
        // minutos em segundo plano, parando a verificação periódica de novo email.
        backgroundActivityToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "Deteção de email em tempo real"
        )
    }

    private func registerLoginItem() {
        if #available(macOS 13.0, *) {
            guard SMAppService.mainApp.status != .enabled else { return }
            try? SMAppService.mainApp.register()
        }
    }

    // MARK: - WebView (só é criado quando a janela é aberta; liberta-se ~1,2GB quando fecha)

    @discardableResult
    private func ensureWebView(loading url: URL? = nil) -> WKWebView {
        if let existing = webView {
            if let url = url {
                existing.load(URLRequest(url: url))
            }
            return existing
        }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore.default()
        let newWebView = WKWebView(frame: .zero, configuration: config)
        newWebView.autoresizingMask = [.width, .height]
        newWebView.navigationDelegate = self
        newWebView.uiDelegate = self
        newWebView.customUserAgent = userAgent
        newWebView.load(URLRequest(url: url ?? gmailInboxURL))
        webView = newWebView
        NSLog("[GmailBar] WebView criado (janela aberta)")
        return newWebView
    }

    private func teardownWebView() {
        guard let webView = webView else { return }
        webView.stopLoading()
        mailWindow.contentView = nil
        self.webView = nil
        NSLog("[GmailBar] WebView libertado (janela fechada)")
    }

    // Domínios que têm de ficar dentro da app (o próprio Gmail, login, imagens inline). Tudo o resto
    // (links clicados dentro de emails) abre no browser predefinido do sistema.
    private func isGmailAppDomain(_ host: String) -> Bool {
        return host == "mail.google.com"
            || host == "accounts.google.com"
            || host.hasSuffix(".googleusercontent.com")
            || host.hasSuffix(".gstatic.com")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, let host = url.host else {
            decisionHandler(.allow)
            return
        }
        if navigationAction.navigationType == .linkActivated && !isGmailAppDomain(host) {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // Links que o Gmail abre com target="_blank" (ex: anexos, links em emails) — manda para o browser do sistema.
        if let url = navigationAction.request.url {
            NSWorkspace.shared.open(url)
        }
        return nil
    }

    // MARK: - Verificação periódica leve (feed Atom do Gmail, sem carregar a página toda)

    private func setupFeedChecker() {
        checkForNewMail()
        feedCheckTimer = Timer.scheduledTimer(withTimeInterval: feedCheckIntervalSeconds, repeats: true) { [weak self] _ in
            self?.checkForNewMail()
        }
    }

    private func checkForNewMail() {
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { [weak self] cookies in
            guard let self = self else { return }
            for cookie in cookies where cookie.domain.contains("google.com") {
                HTTPCookieStorage.shared.setCookie(cookie)
            }
            var request = URLRequest(url: gmailFeedURL)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let task = URLSession.shared.dataTask(with: request) { data, response, error in
                if let error = error {
                    NSLog("[GmailBar] falha ao verificar feed: %@", String(describing: error))
                    return
                }
                guard let data = data else { return }
                self.handleFeedData(data)
            }
            task.resume()
        }
    }

    private func handleFeedData(_ data: Data) {
        let delegate = AtomFeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else {
            NSLog("[GmailBar] falha ao fazer parse do feed")
            return
        }
        DispatchQueue.main.async { [weak self] in
            self?.processFeedResult(fullCount: delegate.fullCount, entries: delegate.entries)
        }
    }

    private func processFeedResult(fullCount: Int, entries: [AtomFeedParser.Entry]) {
        NSLog("[GmailBar] feed verificado: unread=%d (anterior=%d, inicializado=%@, entradas=%d)", fullCount, lastUnreadCount, hasInitializedUnreadCount ? "sim" : "não", entries.count)
        if !hasInitializedUnreadCount {
            hasInitializedUnreadCount = true
            lastUnreadCount = fullCount
            updateStatusIcon(unread: fullCount)
            return
        }

        if fullCount > lastUnreadCount, let latest = entries.first {
            NSLog("[GmailBar] email novo detetado via feed (unread %d > %d)", fullCount, lastUnreadCount)
            sendNewMailNotification(unread: fullCount, sender: latest.sender, subject: latest.subject, snippet: latest.snippet, openURL: latest.link)
        }

        // Só mexe no botão da barra de menu quando a contagem muda: reatribuir a imagem/título a
        // cada verificação (mesmo sem alterações) pode coincidir com um clique do utilizador e fazer
        // com que esse clique seja perdido (só resolvido no clique seguinte).
        if fullCount != lastUnreadCount {
            lastUnreadCount = fullCount
            updateStatusIcon(unread: fullCount)
        }
    }

    // MARK: - Status item (ícone na barra de menu)

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.action = #selector(statusItemClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        updateStatusIcon(unread: 0)
    }

    private func updateStatusIcon(unread: Int) {
        guard let button = statusItem.button else { return }
        if unread > 0 {
            let image = NSImage(systemSymbolName: "envelope.badge.fill", accessibilityDescription: "Gmail (\(unread) por ler)")
            let config = NSImage.SymbolConfiguration(paletteColors: [.systemRed])
            button.image = image?.withSymbolConfiguration(config)
            button.image?.isTemplate = false
            button.title = " \(unread)"
        } else {
            let image = NSImage(systemSymbolName: "envelope.fill", accessibilityDescription: "Gmail")
            image?.isTemplate = true
            button.image = image
            button.title = ""
        }
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp {
            showContextMenu()
            return
        }
        toggleWindow()
    }

    private func showContextMenu() {
        let menu = NSMenu()
        let refreshItem = NSMenuItem(title: "Atualizar", action: #selector(refresh), keyEquivalent: "r")
        refreshItem.target = self
        let browserItem = NSMenuItem(title: "Abrir no navegador", action: #selector(openInBrowser), keyEquivalent: "")
        browserItem.target = self
        let quitItem = NSMenuItem(title: "Sair", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self

        menu.addItem(refreshItem)
        menu.addItem(browserItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func refresh() {
        if let webView = webView {
            webView.reload()
        } else {
            showWindow()
        }
    }

    @objc private func openInBrowser() {
        NSWorkspace.shared.open(webView?.url ?? gmailInboxURL)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Janela (redimensionável)

    private func setupWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 720),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Gmail"
        window.minSize = NSSize(width: 360, height: 480)
        window.isReleasedWhenClosed = false
        window.delegate = self
        mailWindow = window

        // Restaura posição/tamanho da última vez; se for a primeira vez, posiciona perto do ícone.
        if !mailWindow.setFrameUsingName("GmailBarMainWindow") {
            mailWindow.center()
        }
        mailWindow.setFrameAutosaveName("GmailBarMainWindow")
    }

    private func toggleWindow() {
        if mailWindow.isVisible {
            hideWindow()
        } else {
            showWindow()
        }
    }

    private func showWindow(loading url: URL? = nil) {
        let webView = ensureWebView(loading: url)
        mailWindow.contentView = webView
        mailWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func hideWindow() {
        mailWindow.orderOut(nil)
        teardownWebView()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hideWindow()
        return false
    }

    // MARK: - Notificações

    private func setupNotifications() {
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            NSLog("[GmailBar] autorização de notificações: granted=%@ error=%@", granted ? "sim" : "não", String(describing: error))
        }
    }

    private func sendNewMailNotification(unread: Int, sender: String?, subject: String?, snippet: String?, openURL: String?) {
        let content = UNMutableNotificationContent()

        if let sender = sender, !sender.isEmpty {
            content.title = sender
        } else {
            content.title = "Gmail"
        }

        if let subject = subject, !subject.isEmpty {
            content.subtitle = subject
        } else if unread > 1 {
            content.subtitle = "\(unread) emails novos por ler"
        }

        if let snippet = snippet, !snippet.isEmpty {
            content.body = snippet
        } else {
            content.body = unread == 1 ? "Tens 1 email novo por ler." : "Tens \(unread) emails novos por ler."
        }
        content.sound = .default
        if let openURL = openURL, !openURL.isEmpty {
            content.userInfo = ["openURL": openURL]
        }

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            NSLog("[GmailBar] resultado do envio da notificação: error=%@", String(describing: error))
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if let urlString = response.notification.request.content.userInfo["openURL"] as? String, let url = URL(string: urlString) {
            showWindow(loading: url)
        } else {
            showWindow()
        }
        completionHandler()
    }
}

// MARK: - Parser do feed Atom do Gmail (mail.google.com/mail/feed/atom)

final class AtomFeedParser: NSObject, XMLParserDelegate {
    struct Entry {
        var sender: String
        var subject: String
        var snippet: String
        var link: String?
    }

    var fullCount: Int = 0
    var entries: [Entry] = []

    private var currentText = ""
    private var inEntry = false
    private var currentSender = ""
    private var currentSubject = ""
    private var currentSnippet = ""
    private var currentLink: String?

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentText = ""
        if elementName == "entry" {
            inEntry = true
            currentSender = ""
            currentSubject = ""
            currentSnippet = ""
            currentLink = nil
        }
        if elementName == "link", inEntry, attributeDict["rel"] == "alternate" {
            currentLink = attributeDict["href"]
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let text = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        if elementName == "fullcount" {
            fullCount = Int(text) ?? fullCount
            return
        }
        guard inEntry else { return }
        switch elementName {
        case "title":
            currentSubject = text
        case "summary":
            currentSnippet = text
        case "name":
            if currentSender.isEmpty { currentSender = text }
        case "entry":
            entries.append(Entry(sender: currentSender, subject: currentSubject, snippet: currentSnippet, link: currentLink))
            inEntry = false
        default:
            break
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
