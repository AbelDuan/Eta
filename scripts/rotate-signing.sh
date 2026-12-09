#!/usr/bin/env bash
# 只在必须更换密钥时使用：把旧钥 -> 新钥的轮换关系写入 lineage，之后新钥签的包
# 在 Android 9+（本项目 minSdk 34）上可以覆盖旧钥安装的包，不必卸载。
# lineage.bin 一旦生成必须永久保存，丢失后旧版本用户只能卸载重装。
#
# 用法：
#   ./scripts/rotate-signing.sh OLD.jks NEW.jks in.apk out.apk
# 环境变量：OLD_PASS / NEW_PASS / OLD_ALIAS(默认 eta) / NEW_ALIAS(默认 eta)
set -euo pipefail
OLD_KS="${1:?旧 keystore}"; NEW_KS="${2:?新 keystore}"
IN_APK="${3:?输入 APK}"; OUT_APK="${4:?输出 APK}"
OLD_ALIAS="${OLD_ALIAS:-eta}"; NEW_ALIAS="${NEW_ALIAS:-eta}"
OLD_PASS="${OLD_PASS:?需要旧 keystore 口令}"; NEW_PASS="${NEW_PASS:?需要新 keystore 口令}"
LINEAGE="${LINEAGE:-$(dirname "$OLD_KS")/lineage.bin}"

apksigner rotate --out "$LINEAGE" \
  --old-signer --ks "$OLD_KS" --ks-key-alias "$OLD_ALIAS" --ks-pass "pass:$OLD_PASS" \
  --new-signer --ks "$NEW_KS" --ks-key-alias "$NEW_ALIAS" --ks-pass "pass:$NEW_PASS"

apksigner sign --ks "$NEW_KS" --ks-key-alias "$NEW_ALIAS" --ks-pass "pass:$NEW_PASS" \
  --lineage "$LINEAGE" --rotation-min-sdk-version 28 \
  --min-sdk-version 34 --v3-signing-enabled true \
  --in "$IN_APK" --out "$OUT_APK"

apksigner verify --print-certs --print-rotation-min-sdk-version "$OUT_APK"
echo "lineage 已写入 $LINEAGE —— 必须与新旧两份 keystore 一起离线备份。"
