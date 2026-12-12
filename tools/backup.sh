#!/bin/zsh
# Copy GlanceDict's local data folder before installing a newer build.
# The SwiftData store needs its -wal/-shm companions; copying only GlanceDict.store can lose recent writes.
set -euo pipefail

support="$HOME/Library/Application Support/GlanceDict"
store="$support/GlanceDict.store"
stamp=$(date +%Y-%m-%d-%H%M%S)
dest="${1:-$HOME/Desktop/GlanceDict-backup-$stamp}"

if pgrep -x GlanceDict >/dev/null; then
  print -u2 "GlanceDict 正在运行。先退出 App 再备份，避免复制到写入一半的数据库。"
  exit 1
fi
if [[ ! -f "$store" ]]; then
  print -u2 "没有找到数据库：$store"
  exit 1
fi
if [[ -e "$dest" ]]; then
  print -u2 "目标已存在，不覆盖：$dest"
  exit 1
fi
if [[ "$dest" == "$support"/* ]]; then
  print -u2 "备份目标不能放在数据目录里面：$dest"
  exit 1
fi

mkdir -p "$dest"
ditto "$support" "$dest"

check=$(sqlite3 "$dest/GlanceDict.store" "PRAGMA quick_check;" 2>&1)
if [[ "$check" != "ok" ]]; then
  print -u2 "备份的数据库未通过 quick_check：$check"
  exit 1
fi

summary=""
for table in ZLOOKUPRECORD ZVOCABULARYITEM ZREVIEWEVENT; do
  n=$(sqlite3 "$dest/GlanceDict.store" "select count(*) from $table;" 2>/dev/null || true)
  summary="$summary $table=${n:-missing}"
done
files=$(cd "$dest" && find . -type f -print0 | sort -z | xargs -0 shasum -a 256)

print "created at: $(date '+%Y-%m-%d %H:%M:%S %z')" > "$dest/manifest.txt"
print "source: $support" >> "$dest/manifest.txt"
print "quick_check: $check" >> "$dest/manifest.txt"
print "rows:$summary" >> "$dest/manifest.txt"
print "" >> "$dest/manifest.txt"
print "files (sha256):" >> "$dest/manifest.txt"
print -r -- "$files" >> "$dest/manifest.txt"

print "备份完成：$dest"
print "quick_check: ok；rows:$summary"
print "回退：退出 App，把 $support 整个移到别处，再把备份文件夹复制回同一路径。"
print "用建备份时的同一 Build 或更高 Build 打开；旧 Build 直接打开新库会丢数据。"
