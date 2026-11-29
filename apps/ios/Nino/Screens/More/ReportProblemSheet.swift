// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import PhotosUI
import SwiftUI

/// Sorun Bildir taslağı (uygulama açık kaldıkça bellekte durur).
@MainActor
final class ReportDraft: ObservableObject {
    static let shared = ReportDraft()
    @Published var text = ""
    @Published var photos: [ReportPhoto] = []
    /// Hazırlanan (küçültülen) fotoğraf sayısı; sürerken Gönder kapalı.
    @Published var preparing = 0
    @Published var attachError: ReportPhoto.Failure?

    var canAdd: Bool { photos.count < ReportPhoto.maxCount }

    func add(_ new: [ReportPhoto], failed: Bool) {
        let merged = ReportPhoto.merge(photos, new)
        photos = merged.photos
        attachError = merged.limited ? .limit : (failed ? .unreadable : nil)
    }

    func remove(_ id: UUID) {
        photos.removeAll { $0.id == id }
        attachError = nil
    }
}

/// Sorun Bildir: Mac'teki gibi tek ekran. Yazı alanı, fotoğraf ekleme alanı, Gönder.
/// Nino'nun gördükleri, cihaz özeti ve uygulama günlüğü gövdeye kendiliğinden eklenir (ekranda gösterilmez).
struct ReportProblemSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var draft = ReportDraft.shared
    @State private var sending = false
    @State private var sent = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            DarkSheetHeader(title: L("report.title")) { dismiss() }
                .readableColumn()
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.isPad ? 24 : 18)
                .padding(.bottom, 6)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .readableColumn()
                    .padding(.horizontal, DS.Space.screen)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            DarkFooter {
                if !sent {
                    Button { Task { await send() } } label: {
                        HStack(spacing: 8) {
                            if sending { ProgressView().tint(.white) }
                            Text(sending ? L("report.status.sending") : L("common.send"))
                        }
                    }
                    .buttonStyle(SettingsButtonStyle(kind: .primary, fullWidth: true))
                    .disabled(sending || draft.preparing > 0)
                }
            }
        }
        .disabled(sending)
        // Sayfa (sheet) kökün yön ayarını her zaman almıyor; Arapça/Urduca'da sağdan sola kesin olsun.
        .environment(\.layoutDirection, Languages.direction(for: model.settings.targetLanguage))
        .darkPageChrome()
    }

    @ViewBuilder private var content: some View {
        if sent {
            SettingsCard {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 28)).foregroundStyle(SettingsStyle.success)
                    Text(L("report.thanks")).font(SettingsStyle.headline)
                }
            }
        } else {
            editor
            ReportPhotoZone(draft: draft)
            if let failure = draft.attachError {
                NoteLine(text: L(failure == .limit ? "report.attach.limit" : "report.attach.unreadable"),
                         color: SettingsStyle.warning)
            }
            if let error { NoteLine(text: error, color: SettingsStyle.warning) }
            SettingsHint(L("report.footer"))
        }
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $draft.text)
                .scrollContentBackground(.hidden)
                .font(SettingsStyle.row)
                .foregroundStyle(SettingsStyle.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .frame(minHeight: 160)
                .settingsGlass(cornerRadius: SettingsStyle.controlRadius)
                .onChange(of: draft.text) { _, _ in error = nil }
            if draft.text.isEmpty {
                Text(L("report.description.placeholder"))
                    .font(SettingsStyle.row).foregroundStyle(SettingsStyle.secondary.opacity(0.85))
                    .padding(.horizontal, 13).padding(.vertical, 12)
                    .allowsHitTesting(false)
            }
        }
    }

    private func send() async {
        sending = true
        error = nil
        defer { sending = false }
        let typed = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        var text = typed.isEmpty ? "[Elle gönderildi] Açıklama yazılmadı; Nino'nun gördükleri aşağıda." : typed
        text += "\n\n— Nino'nun gördükleri —"
        let logFile = model.tvInstallFiles.logFile
        let version = AppInfo.version
        let log = await Task.detached(priority: .userInitiated) {
            ReportLog.collect(tvInstallLog: logFile, appVersion: version)
        }.value
        var body: [String: Any] = ["v": 1, "install": NinoServer.installID(folders: model.folders), "app": AppInfo.version,
                                   "platform": "ios", "language": Languages.normalized(model.settings.targetLanguage),
                                   "text": String(text.prefix(4000)),
                                   "device": DeviceInfo.summary(model),
                                   "log": log]
        if !draft.photos.isEmpty { body["images"] = draft.photos.prefix(ReportPhoto.maxCount).map(\.json) }
        if let game = model.currentGameID { body["game"] = game }
        if let data = try? JSONSerialization.data(withJSONObject: body), data.count > ReportLog.maxBodyBytes {
            error = L("report.error.toolarge")
            return
        }
        do {
            _ = try await NinoServer.post("v1/reports", body: body, agent: "nino-report/1", timeout: 120)
            sent = true
            try? await Task.sleep(for: .milliseconds(1600))
            draft.text = ""
            draft.photos = []
            draft.attachError = nil
            dismiss()
        } catch {
            switch error as? NinoServer.Failure ?? .server {
            case .tooMany: self.error = L("report.error.dailylimit")
            case .offline: self.error = L("report.error.network")
            case .tooLarge: self.error = L("report.error.toolarge")
            default: self.error = L("report.error.generic")
            }
        }
    }
}

/// Fotoğraf ekleme alanı: boşken büyük kesikli kutu; fotoğraf varsa küçük resimler (köşede çıkarma) ve "+" kutusu.
/// Dokununca fotoğraf arşivi açılır (ekran görüntüleri dahil); seçilenler arka planda küçültülür.
struct ReportPhotoZone: View {
    @ObservedObject var draft: ReportDraft
    @State private var picks: [PhotosPickerItem] = []

    private static let tile = CGSize(width: 88, height: 66)

    var body: some View {
        Group {
            if draft.photos.isEmpty { emptyZone } else { filledZone }
        }
        .onChange(of: picks) { _, items in load(items) }
    }

    private func picker<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        PhotosPicker(selection: $picks, maxSelectionCount: max(1, ReportPhoto.maxCount - draft.photos.count),
                     selectionBehavior: .ordered, matching: .images, photoLibrary: .shared(), label: label)
            .buttonStyle(.plain)
            .disabled(!draft.canAdd || draft.preparing > 0)
    }

    private var emptyZone: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsStyle.controlRadius, style: .continuous)
        return picker {
            VStack(spacing: DS.Space.inline) {
                Image(systemName: draft.preparing > 0 ? "hourglass" : "photo.badge.plus")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(SettingsStyle.accentText)
                Text(L("report.attach.add")).font(SettingsStyle.headline).foregroundStyle(SettingsStyle.text)
                Text(L("report.attach.hint"))
                    .font(SettingsStyle.caption).foregroundStyle(SettingsStyle.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 116)
            .padding(.horizontal, DS.Space.tile)
            .background(shape.fill(SettingsStyle.glassFill))
            .overlay(DarkDashedBorder())
            .contentShape(shape)
        }
    }

    private var filledZone: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Space.gap) {
                ForEach(draft.photos) { photo in thumbnail(photo) }
                if draft.canAdd { addTile }
            }
            .padding(DS.Space.gap)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: SettingsStyle.controlRadius, style: .continuous).fill(SettingsStyle.glassFill))
        .overlay(DarkDashedBorder())
    }

    private func thumbnail(_ photo: ReportPhoto) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return Group {
            if let image = UIImage(data: photo.jpeg) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                SettingsStyle.surface2
            }
        }
        .frame(width: Self.tile.width, height: Self.tile.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(SettingsStyle.border, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            Button { draft.remove(photo.id) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.black.opacity(0.55)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1))
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("report.attach.remove")))
        }
    }

    private var addTile: some View {
        picker {
            Image(systemName: draft.preparing > 0 ? "hourglass" : "plus")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(SettingsStyle.accentText)
                .frame(width: Self.tile.width, height: Self.tile.height)
                .background(RoundedRectangle(cornerRadius: 12).fill(SettingsStyle.surface2))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .accessibilityLabel(Text(L("report.attach.add")))
    }

    private func load(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        picks = []
        draft.preparing += 1
        Task { @MainActor in
            var datas: [Data] = []
            var failed = false
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) { datas.append(data) } else { failed = true }
            }
            let prepared = await Task.detached(priority: .userInitiated) { () -> (photos: [ReportPhoto], limit: Bool, bad: Bool) in
                var photos: [ReportPhoto] = []
                var limit = false
                var bad = false
                for data in datas {
                    do { photos.append(try ReportPhoto.prepare(data: data)) } catch ReportPhoto.Failure.limit { limit = true } catch { bad = true }
                }
                return (photos, limit, bad)
            }.value
            draft.add(prepared.photos, failed: failed || prepared.bad)
            if prepared.limit, draft.attachError == nil { draft.attachError = .limit }
            draft.preparing -= 1
        }
    }
}
