import SwiftData
import SwiftUI

/// Settings › 词典与同步: which dictionaries are available, the iCloud sync status and the flomo address.
struct SourceSettings: View {
    @EnvironmentObject private var store: RecordStore
    private let system = SystemDictionary.shared
    @AppStorage(AppSettings.iCloudSyncEnabledKey) private var isSyncEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isTroubleshooting = false
    @Query private var records: [LookupRecord]
    @Query private var vocabulary: [VocabularyItem]

    var body: some View {
        SectionBlock(title: "词典来源") {
            SettingsCard {
                SourceRow(title: "有道词典（网页接口）", status: "可用，需联网；查询失败时浮窗会提示", isOK: true)
                ForEach(SystemDictionary.Book.allCases, id: \.self) { book in
                    RowDivider()
                    SourceRow(title: book.displayName,
                              status: system.isInstalled(book) ? "已安装" : "未安装：打开“词典”App › 设置，勾选这本词典",
                              isOK: system.isInstalled(book))
                }
                if !system.isPrivateAPIAvailable {
                    RowDivider()
                    SourceRow(title: "系统词典富文本", status: "接口不可用，只能显示纯文本", isOK: false)
                }
                RowDivider()
                SourceRow(title: "离线词典（ECDICT）",
                          status: AppCoordinator.shared?.service.offlineOpenError ?? "已内置，断网时使用",
                          isOK: AppCoordinator.shared?.service.offlineOpenError == nil)
            }
        }
        SectionBlock(title: "iCloud 同步") {
            SettingsCard {
                syncStatus.padding(.vertical, 16)
                RowDivider()
                Toggle(isOn: $isSyncEnabled) {
                    SettingsLabel(title: "开启 iCloud 同步",
                                  detail: "在同一 Apple ID 的 Mac 之间同步查询记录和生词本。关闭后本地记录仍保留，已上传的 iCloud 记录不会删除。")
                }
                if isSyncEnabled != store.isSyncEnabledAtLaunch {
                    RowDivider()
                    SettingsRow(title: "重启后生效。当前仍按启动时的设置运行。") {
                        Button("重新启动以应用") { AppCoordinator.shared?.relaunch() }
                    }
                }
                if store.isSyncEnabledAtLaunch {
                    RowDivider()
                    troubleshooting
                }
            }
        }
        .task { await store.checkICloudAccount() }
        FlomoSettings()
    }

    /// Whether sync runs, when it last succeeded, and the last problem.
    private var syncStatus: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: store.isSyncEnabledAtLaunch ? "icloud" : "icloud.slash")
                    .appFont(size: 15).foregroundStyle(GD.Palette.text2)
                Text(store.isSyncEnabledAtLaunch ? "已开启，同一 Apple ID 的 Mac 之间自动同步" : "已关闭，仅保存在本机")
                    .appFont(size: 14, weight: .medium)
            }
            if store.isSyncEnabledAtLaunch {
                Text(store.lastSyncedAt.map { "上次成功同步：\($0.formatted(date: .abbreviated, time: .shortened))" }
                     ?? "还没有成功同步过")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text2)
            }
            if let problem = store.storeOpenError {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            } else if let problem = store.syncProblem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
    }

    /// Says exactly what was requested and what is known: a later export is not proof that every record
    /// in the batch reached iCloud, so this never calls the batch complete.
    private var requeueDetail: String {
        if let error = store.requeueError {
            return store.isTemporary ? error : "\(error)可以再点一次。"
        }
        guard let requested = store.requeueRequestedAt else {
            return "另一台 Mac 看不到这台的旧记录时点一次。内容不变，不会删除任何数据。"
        }
        let when = requested.formatted(date: .abbreviated, time: .shortened)
        let count = "已请求重新上传 \(store.requeueRequestedCount) 条记录（\(when)）。"
        return store.hasExportedSinceRequest
            ? count + "之后 iCloud 完成过一次导出，但这不代表每条记录都已上传；可在另一台 Mac 上确认。"
            : count + "上传由 iCloud 排队处理，这里看不到每条记录是否已完成。"
    }

    /// Counts and the re-upload stay folded away: they are for fixing sync, not for everyday settings.
    @ViewBuilder
    private var troubleshooting: some View {
        Button {
            withAnimation(Motion.change(reducesMotion)) { isTroubleshooting.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right").appFont(size: 10, weight: .semibold)
                    .rotationEffect(.degrees(isTroubleshooting ? 90 : 0))
                Text("同步遇到问题？").appFont(size: 13)
                Spacer(minLength: 0)
            }
            .foregroundStyle(GD.Palette.text2)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isTroubleshooting ? .isSelected : [])
        if isTroubleshooting {
            VStack(alignment: .leading, spacing: 0) {
                Text("这台 Mac 上有 \(records.count) 条查询记录、\(vocabulary.count) 个生词。")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text2)
                SettingsRow(title: "重新上传全部记录", detail: requeueDetail) {
                    Button("重新上传") { store.requeueAllForUpload() }
                }
            }
            .padding(.bottom, 4)
            .transition(Motion.reveal(reducesMotion))
        }
    }
}

private struct SourceRow: View {
    let title: String
    let status: String
    let isOK: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: isOK ? "checkmark" : "exclamationmark.triangle")
                .appFont(size: 11, weight: .semibold)
                .foregroundStyle(isOK ? GD.Palette.text3 : GD.Palette.text)
                .frame(width: 14)
            Text(title).appFont(size: 13)
            Spacer(minLength: 12)
            Text(status).appFont(size: 11).foregroundStyle(GD.Palette.text2).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
    }
}
