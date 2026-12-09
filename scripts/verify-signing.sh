#!/usr/bin/env bash
# 校验签名基线：keystore 证书指纹 + 产物 APK 签名证书指纹必须与基线完全一致。
# 用法：
#   ./scripts/verify-signing.sh --keystore ../eta-keys/eta-release.jks APK [APK...]
#   APKSIGNER=/path/to/apksigner KEYTOOL=/path/to/keytool ./scripts/verify-signing.sh APK
# 退出码：0 全部一致；1 任一不一致；2 参数/工具缺失。
set -euo pipefail

# 基线：在设备上执行 apksigner verify --print-certs 得到的证书 SHA-256（小写、无冒号）
EXPECTED_CERT_SHA256="5c83ce1289c65874782b9ebdbafe6ff97d5cda3d2a83fc9990e2f010991e6862"
EXPECTED_SUBJECT_HINT="CN=Eta Mod"

APKSIGNER="${APKSIGNER:-apksigner}"
KEYTOOL="${KEYTOOL:-keytool}"

keystore=""
apks=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --keystore) keystore="${2:?--keystore 需要路径}"; shift 2 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) apks+=("$1"); shift ;;
  esac
done

fail=0

if [[ -n "$keystore" ]]; then
  [[ -f "$keystore" ]] || { echo "FAIL keystore 不存在: $keystore"; exit 2; }
  pass_file="$(dirname "$keystore")/store.pass"
  storepass="${ETA_RELEASE_STORE_PASSWORD:-}"
  [[ -z "$storepass" && -f "$pass_file" ]] && storepass="$(cat "$pass_file")"
  [[ -n "$storepass" ]] || { echo "FAIL 需要 ETA_RELEASE_STORE_PASSWORD 或 $pass_file"; exit 2; }
  alias="${ETA_RELEASE_KEY_ALIAS:-eta}"
  cert="$("$KEYTOOL" -exportcert -rfc -alias "$alias" \
            -keystore "$keystore" -storepass "$storepass" 2>/dev/null \
          | openssl x509 -noout -fingerprint -sha256 2>/dev/null \
          | sed 's/^.*=//' | tr -d ':' | tr 'A-F' 'a-f')"
  if [[ "$cert" == "$EXPECTED_CERT_SHA256" ]]; then
    echo "OK   keystore  $keystore  cert-sha256=$cert"
  else
    echo "FAIL keystore  $keystore  cert-sha256=${cert:-<读取失败>} 期望 $EXPECTED_CERT_SHA256"
    fail=1
  fi
fi

for apk in "${apks[@]:-}"; do
  [[ -z "$apk" ]] && continue
  if [[ ! -f "$apk" ]]; then
    echo "FAIL apk 不存在: $apk"; fail=1; continue
  fi
  out="$("$APKSIGNER" verify --print-certs "$apk" 2>&1)" || {
    echo "FAIL apk 签名校验不通过: $apk"; echo "$out" | sed 's/^/     /'; fail=1; continue; }
  # 兼容两种输出：Debian 版无冒号分组，build-tools 37 带冒号和 "Signer #1:" 前缀。
  # 先删掉所有冒号，再取第一段 64 位十六进制（SHA-256）；SHA-1(40)/MD5(32) 不会误匹配。
  cert="$(printf '%s\n' "$out" | tr -d ':' | grep -m1 -oE '[0-9A-Fa-f]{64}' \
          | tr 'A-F' 'a-f')" || true
  subject="$(printf '%s\n' "$out" | sed -n 's/.*certificate DN: *//p' | head -1)"
  if [[ "$cert" == "$EXPECTED_CERT_SHA256" && "$subject" == *"$EXPECTED_SUBJECT_HINT"* ]]; then
    echo "OK   apk       $apk  cert-sha256=$cert  dn=\"$subject\""
  else
    echo "FAIL apk       $apk  cert-sha256=${cert:-<无>}  dn=\"${subject:-<无>}\" 期望 $EXPECTED_CERT_SHA256"
    fail=1
  fi
done

[[ $fail -eq 0 ]] && echo "结论：签名一致，可覆盖安装。" || echo "结论：签名不一致，覆盖安装会失败。"
exit $fail
