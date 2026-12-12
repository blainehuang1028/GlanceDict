# 升级前备份与回退

1.2 起数据库模式有迁移（标签、复习事件）。旧 Build 直接打开新库会截断持久历史，再用新 Build 打开时标签和复习事件已经丢失，所以升级前先做完整备份，回退时整份恢复，不能只替换 `GlanceDict.store`。

## 备份

退出 GlanceDict（脚本会检查，运行中直接拒绝），在仓库根目录运行：

```sh
./tools/backup.sh
```

默认写到 `~/Desktop/GlanceDict-backup-<时间>`，也可以传一个目标路径。脚本用 `ditto` 复制整个 `~/Library/Application Support/GlanceDict`，包括 `GlanceDict.store` 的 `-wal`、`-shm` 伴随文件和 `GlanceDict_ckAssets`，然后：

- 对备份副本跑 `PRAGMA quick_check`，不通过就报错退出；
- 记录 `ZLOOKUPRECORD`、`ZVOCABULARYITEM`、`ZREVIEWEVENT` 的行数（表还没用到时显示 `missing`）；
- 在 `manifest.txt` 写入时间、来源、校验结果、行数和每个文件的 SHA-256。

备份只读源文件，不写数据库，也不碰 iCloud。

## 回退

1. 退出 GlanceDict。
2. 需要隔离同步时先断网，或在 App 设置里关掉 iCloud 同步，避免旧数据被重新上传。
3. 把 `~/Library/Application Support/GlanceDict` 整个移到别处留档，不要直接删。
4. 把备份文件夹复制回 `~/Library/Application Support/GlanceDict`，确认 `GlanceDict.store`、`-wal`、`-shm` 都在。
5. 用建备份时的同一 Build 或更高 Build 打开。

已经在 Build 30 写过标签或复习事件、又没有升级前备份的设备，不要直接降级：优先发更高 Build 前向修复。

## 边界

- 这个备份只在做备份的这台 Mac 上，iCloud 里的副本不在其中；两台 Mac 要各自备份。
- 恢复后是否重新开启 iCloud 同步由使用者决定；开启后云端与恢复的本地库会合并。
- 公证包、真实 Sparkle 升级和正式安装仍未验证，备份脚本不能替代这些发布前检查。
