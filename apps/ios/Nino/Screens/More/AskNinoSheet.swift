// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

/// "Nino'ya Sor" sohbeti (uygulama açık kaldıkça bellekte durur).
@MainActor
final class AssistantChat: ObservableObject {
    static let shared = AssistantChat()

    struct Message: Identifiable, Equatable {
        enum Role: String { case user, assistant, error }
        let id = UUID()
        let role: Role
        let text: String
        var reportSent = false
        var offersReport = false
        var failed = false
        /// Nino'nun sorduğu seçenekli sorunun seçenekleri (son balonun altında düğme olur).
        var options: [String] = []
    }

    /// Cevaptaki `options` (yalnız metinler, en çok 8, boşlar atılır).
    static func options(from reply: [String: Any]) -> [String] {
        let raw = reply["options"] as? [Any] ?? []
        let list = raw.compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return Array(list.map { String($0.prefix(80)) }.prefix(8))
    }

    /// Son Nino balonunun seçenekleri: cevap beklenmiyorsa ve son ileti Nino'nunsa.
    var pendingOptions: [String] {
        guard !waiting, let last = messages.last, last.role == .assistant else { return [] }
        return last.options
    }

    @Published var messages: [Message] = []
    @Published var waiting = false
    private var task: Task<Void, Never>?

    func reset() {
        task?.cancel()
        waiting = false
        messages = []
    }

    func send(_ text: String, model: AppModel) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !waiting else { return }
        messages.removeAll { $0.role == .error }
        messages.append(Message(role: .user, text: trimmed))
        request(model: model)
    }

    func retry(model: AppModel) {
        guard let i = messages.lastIndex(where: { $0.role == .user }) else { return }
        messages[i].failed = false
        messages.removeAll { $0.role == .error }
        request(model: model)
    }

    private func request(model: AppModel) {
        waiting = true
        let history = messages.filter { $0.role != .error && !$0.failed }.suffix(24).map {
            ["role": $0.role.rawValue, "text": String($0.text.prefix(2000))]
        }
        var body: [String: Any] = ["v": 1, "install": NinoServer.installID(folders: model.folders), "app": AppInfo.version,
                                   "platform": "ios", "language": Loc.language, "messages": Array(history),
                                   "device": DeviceInfo.summary(model)]
        if let game = model.currentGameID { body["game"] = game }
        let logFile = model.tvInstallFiles.logFile
        task = Task {
            defer { waiting = false }
            // Günlüğün sonu: modele gitmez, yalnız yardımcı bir bildirim açarsa ona eklenir (yardımcı bildirimlerinde
            // günlük yoktu, sorunlar sebepsiz kalıyordu). Gizlilik metninde yazılı.
            var payload = body
            payload["log"] = await Task.detached(priority: .userInitiated) {
                String(ReportLog.collect(tvInstallLog: logFile, appVersion: AppInfo.version).suffix(60_000))
            }.value
            do {
                let reply = try await NinoServer.post("v1/assistant", body: payload, agent: "nino-assistant/1", timeout: 90)
                guard let text = reply["reply"] as? String, !text.isEmpty else { throw NinoServer.Failure.server }
                // Nino'nun metni değiştirilmeden saklanır ve geçmişte aynen geri gider (sunucu durumu bundan çıkarır).
                messages.append(Message(role: .assistant, text: text, reportSent: (reply["report"] as? String) != nil,
                                        options: Self.options(from: reply)))
            } catch {
                let f = error as? NinoServer.Failure ?? .server
                let retryable = [.busy, .offline, .server].contains(f)
                if retryable, let i = messages.lastIndex(where: { $0.role == .user }) { messages[i].failed = true }
                messages.append(Message(role: .error, text: Self.text(f), offersReport: f == .notReady || f == .tooMany))
            }
        }
    }

    private static func text(_ f: NinoServer.Failure) -> String {
        switch f {
        case .notReady: L("ask.error.notready")
        case .tooMany: L("ask.error.dailylimit")
        case .busy: L("ask.error.busy")
        case .tooLarge: L("ask.error.toolarge")
        case .rejected: L("ask.error.unreadable")
        case .offline, .server: L("ask.error.network")
        }
    }
}

struct AskNinoSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var chat = AssistantChat.shared
    @State private var draft = ""
    @State private var report = false

    private var suggestions: [String] {
        [L("setup.combo.tvphone"), L("setup.combo.monitor"), L("setup.combo.xbox"), L("ask.suggest.tvinstall")]
    }

    /// Öneri / seçenek düğmeleri (arayüz yönüne göre akar; Arapçada sağdan sola). Mac'teki gibi koyu mavi kapsül.
    private func chips(_ items: [String]) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { s in
                Button { chat.send(s, model: model) } label: {
                    Text(s)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(SettingsStyle.accentText)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Capsule().fill(Color(rgb: 0x132A55)))
                        .overlay(Capsule().strokeBorder(SettingsStyle.accent.opacity(0.35), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 36)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(SettingsStyle.border.opacity(0.6)).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        botBubble(L("ask.greeting"))
                        if chat.messages.isEmpty {
                            chips(suggestions)
                        }
                        ForEach(chat.messages) { m in message(m) }
                        // Seçenekli soru: düğmeye basınca etiket birebir kullanıcı iletisi olur; yazmaya başlayınca kalkar.
                        if draft.isEmpty, !chat.pendingOptions.isEmpty {
                            chips(chat.pendingOptions)
                        }
                        if chat.waiting {
                            HStack(alignment: .bottom, spacing: 8) {
                                BotFace(size: 28, thinking: true)
                                TypingDots(color: SettingsStyle.secondary)
                                    .padding(.horizontal, 14).padding(.vertical, 14)
                                    .settingsGlass(cornerRadius: 18)
                                    .accessibilityLabel(Text(L("ask.typing")))
                            }
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .readableColumn()
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: chat.messages.count) { _, _ in withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("end") } }
                .onChange(of: chat.waiting) { _, _ in withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("end") } }
                .onAppear { proxy.scrollTo("end") }
            }
            composer
        }
        // Sayfa (sheet) kökün yön ayarını her zaman almıyor; Arapça/Urduca'da sağdan sola kesin olsun.
        .environment(\.layoutDirection, Languages.direction(for: model.settings.targetLanguage))
        .darkPageChrome()
        .sheet(isPresented: $report) { ReportProblemSheet().withAppModel() }
        #if DEBUG
        .onAppear(perform: seedScreenshotChat)
        #endif
    }

    private var header: some View {
        HStack(spacing: 12) {
            BotFace(size: 42, thinking: chat.waiting)
                .frame(width: 50, height: 50)
                .background(Circle().fill(Color.white))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                .shadow(color: SettingsStyle.accent.opacity(0.35), radius: 12, y: 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Nino").font(.system(size: 20, weight: .bold, design: .rounded))
                Text(L("settings.setuphelper")).font(.subheadline).foregroundStyle(SettingsStyle.secondary)
            }
            Spacer(minLength: 0)
            if !chat.messages.isEmpty {
                DarkRoundButton(symbol: "square.and.pencil", label: L("ask.newchat")) { chat.reset() }
            }
            DarkRoundButton(symbol: "xmark", label: L("common.close.alt")) { dismiss() }
        }
        .readableColumn()
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }

    private func botBubble(_ text: String, offersReport: Bool = false) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            BotFace(size: 28)
            VStack(alignment: .leading, spacing: 10) {
                Text(LocalizedStringKey(text)).font(DS.Font.body).foregroundStyle(SettingsStyle.text).textSelection(.enabled)
                if offersReport {
                    Button { report = true } label: {
                        Label(L("report.title"), systemImage: "exclamationmark.bubble")
                    }
                    .buttonStyle(SettingsButtonStyle(kind: .primary))
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .settingsGlass(cornerRadius: 18)
            Spacer(minLength: 32)
        }
    }

    @ViewBuilder private func message(_ m: AssistantChat.Message) -> some View {
        switch m.role {
        case .assistant, .error:
            botBubble(m.text, offersReport: m.offersReport)
            if m.reportSent {
                Label(L("report.status.sent"), systemImage: "checkmark.circle.fill")
                    .font(DS.Font.caption.weight(.semibold)).foregroundStyle(SettingsStyle.success)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(Color(rgb: 0x123527)))
                    .padding(.leading, 36)
            }
        case .user:
            VStack(alignment: .trailing, spacing: 4) {
                HStack {
                    Spacer(minLength: 56)
                    Text(m.text).font(DS.Font.body).foregroundStyle(.white).textSelection(.enabled)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [SettingsStyle.accent, Color(rgb: 0x1F6FD8)],
                                                 startPoint: .top, endPoint: .bottom)))
                        .opacity(m.failed ? 0.6 : 1)
                }
                if m.failed {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(SettingsStyle.danger)
                        Text(L("report.status.failed")).foregroundStyle(SettingsStyle.secondary)
                        Button(L("common.retry")) { chat.retry(model: model) }
                            .fontWeight(.semibold)
                            .foregroundStyle(SettingsStyle.accentText)
                            .disabled(chat.waiting)
                    }
                    .font(DS.Font.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var composer: some View {
        let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !chat.waiting
        return HStack(alignment: .bottom, spacing: 8) {
            TextField(L("ask.input.placeholder"), text: $draft,
                      prompt: Text(L("ask.input.placeholder")).foregroundStyle(SettingsStyle.secondary), axis: .vertical)
                .lineLimit(1...5)
                .font(DS.Font.body)
                .foregroundStyle(SettingsStyle.text)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(minHeight: 44)
                .settingsGlass(cornerRadius: 22)
            Button {
                chat.send(draft, model: model)
                draft = ""
            } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold))
                    .foregroundStyle(canSend ? Color.white : SettingsStyle.secondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(canSend ? AnyShapeStyle(LinearGradient(colors: [SettingsStyle.accent, SettingsStyle.deepNavy],
                                                                                      startPoint: .top, endPoint: .bottom))
                                                      : AnyShapeStyle(SettingsStyle.surface2)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(canSend ? 0.22 : 0.1), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel(Text(L("common.send")))
        }
        .readableColumn()
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background {
            SettingsStyle.bgBottom.opacity(0.85)
                .overlay(alignment: .top) { Rectangle().fill(SettingsStyle.border.opacity(0.6)).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    #if DEBUG
    /// Ekran denemesi: NINO_SCREENSHOT_ASK=chat (ya da typing) ile örnek sohbet görünür; istek gönderilmez.
    private func seedScreenshotChat() {
        guard let mode = ProcessInfo.processInfo.environment["NINO_SCREENSHOT_ASK"], chat.messages.isEmpty else { return }
        chat.messages = [
            .init(role: .user, text: suggestions[0]),
            .init(role: .assistant, text: L("settings.library.detail"), reportSent: true),
            .init(role: .user, text: suggestions[3], failed: true),
            .init(role: .error, text: L("ask.error.notready"), offersReport: true),
        ]
        if mode == "typing" { chat.waiting = true }
    }
    #endif
}
