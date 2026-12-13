#!/usr/bin/env bash
# 上游 Eta 同步工具。
#
#   bash scripts/sync-upstream.sh --check    只比较版本标识；漂移时退出码 1（CI 用）
#   bash scripts/sync-upstream.sh            合入上游 main 到当前分支，并校验版本标识
#
# 版本标识（versionName / versionCode）必须和上游完全一致：本仓库只在源码层打补丁，
# 包名固定 io.github.mangi.eta，版本号跟随上游，这样任何「按版本号比对」的更新检查
# 都能直接发现上游发版。
set -euo pipefail
cd "$(dirname "$0")/.."

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/Mangi-11/Eta.git}"
# github.com 直连不通时用镜像；镜像地址 = 前缀 + 原 URL
UPSTREAM_MIRROR="${UPSTREAM_MIRROR:-https://gh-proxy.com/}"
# github.com 直连有时握手后卡住不返回，必须带超时，否则 --check 会一直挂着
FETCH_TIMEOUT="${FETCH_TIMEOUT:-45}"

fetch_upstream() {
  if ! git remote get-url upstream > /dev/null 2>&1; then
    git remote add upstream "$UPSTREAM_URL"
  fi
  if ! timeout "$FETCH_TIMEOUT" git fetch --quiet upstream main; then
    echo "直连 $UPSTREAM_URL 失败，改用镜像 $UPSTREAM_MIRROR" >&2
    git remote set-url upstream "${UPSTREAM_MIRROR}${UPSTREAM_URL}"
    timeout "$FETCH_TIMEOUT" git fetch --quiet upstream main
  fi
}

# 读出版本标识，输出 "<versionName> <versionCode>"
read_version() {
  local file="$1" name code
  name="$(sed -n 's/^ *versionName = "\(.*\)".*/\1/p' "$file" | head -1)"
  # 上游是字面值 versionCode = <n>；本仓库改成 effectiveVersionCode，字面值落在基线里
  code="$(sed -n 's/^ *versionCode = \([0-9][0-9_]*\).*/\1/p' "$file" | head -1)"
  if [[ -z "$code" ]]; then
    code="$(sed -n 's/^val publishedVersionCode = \([0-9][0-9_]*\).*/\1/p' "$file" | head -1)"
  fi
  printf '%s %s\n' "$name" "${code//_/}"
}

upstream_version() {
  local file
  file="$(mktemp)"
  git show upstream/main:app/build.gradle.kts > "$file"
  read_version "$file"
  rm -f "$file"
}

local_version() {
  read_version app/build.gradle.kts
}

compare() {
  local up local_
  up="$(upstream_version)"
  local_="$(local_version)"
  # CI 从这一行取上游版本，格式固定，勿改
  echo "UPSTREAM_VERSION=${up% *}/${up#* }"
  if [[ "$up" == "$local_" ]]; then
    echo "版本标识一致：versionName/versionCode = ${local_% *}/${local_#* }"
    return 0
  fi
  echo "版本标识漂移：" >&2
  echo "  上游 upstream/main : ${up% *}/${up#* }" >&2
  echo "  本仓库 HEAD        : ${local_% *}/${local_#* }" >&2
  return 1
}

case "${1:-}" in
  --check)
    fetch_upstream
    compare
    ;;
  "")
    fetch_upstream
    if git merge --no-edit upstream/main; then
      echo
      if ! compare; then
        cat >&2 <<'EOF'

合并已完成，但版本标识还停在上一个上游版本。请按上游同步这两处后重新提交：
  app/build.gradle.kts
    val publishedVersionCode = <上游 versionCode>
    versionName = "<上游 versionName>"
EOF
        exit 1
      fi
    else
      echo "存在冲突，按以下顺序处理：" >&2
      echo "  1. git status 查看冲突文件；" >&2
      echo "  2. 版本号冲突一律取上游；本仓库补丁的冲突保留补丁语义；" >&2
      echo "  3. git add -A && git commit；" >&2
      echo "  4. bash scripts/sync-upstream.sh --check 复查版本标识。" >&2
      exit 1
    fi
    ;;
  *)
    echo "用法: bash scripts/sync-upstream.sh [--check]" >&2
    exit 2
    ;;
esac
