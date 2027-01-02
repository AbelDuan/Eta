# Fork 维护说明

本仓库是 [Mangi-11/Eta](https://github.com/Mangi-11/Eta) 的**源码级 fork**：只打补丁，不做品牌拆分。

> 2027-01-01：GitHub 对 public fork 自动禁用了 Actions（fork 级开关，API 改不动）。仓库已迁成独立仓库（同名 `AbelDuan/Eta`，非 fork），签名换成新的 fork 证书 `eta-fork.jks`，旧 fork 留在 `AbelDuan/Eta-fork-legacy` 备查。同步上游仍靠 `upstream` remote，不受影响。
包名、应用名、`versionName`、`versionCode` 全部与上游保持一致，方便任何「按包名 + 版本号比对」的
更新检查直接发现上游发版。

## 版本标识约定

| 项 | 取值 | 位置 |
| --- | --- | --- |
| `applicationId` / `namespace` | `io.github.mangi.eta` | `app/build.gradle.kts`，不改 |
| `versionName` / `versionCode` | 与上游同版本，如 `4.0.3` / `2026122601` | 根目录 `version.properties`，与上游逐字一致 |
| 签名 | 本仓库自有证书 `78d6d0e9…6b6661` | CI 校验，换证书等于所有用户要重装 |

上游 4.0.2 起把版本号收口到 `version.properties`，本仓库直接沿用这份文件、不做覆盖或改写
（`app/build.gradle.kts` 与上游完全相同）；CI 也去掉了上游在非标签构建上追加的 `+<sha>`
构建元数据，所以装到设备上的 `versionName` / `versionCode` 与上游完全一致。

## 签名材料（必须长期保存）

所有后续版本都用**同一张证书**，换了证书老用户就不能直接覆盖安装。签名材料有三份存处：

| 存处 | 内容 |
| --- | --- |
| 本机 `/root/.dsh/keystore/eta-fork.jks`（600）+ `.eta-fork.pass`（600） | 权威副本；口令同时记在 `~/.dsh/ACCOUNT.md` |
| 共享备份 `/sdcard/Download/DSH-Go/backups/Eta-fork/keystore/eta-fork.jks` | 同文件副本，**口令不入共享存储** |
| GitHub 仓库 Secrets（`ETA_RELEASE_KEYSTORE_BASE64` / `ETA_RELEASE_STORE_PASSWORD` / `ETA_RELEASE_KEY_ALIAS` / `ETA_RELEASE_KEY_PASSWORD`） | CI 每次构建用 |

校验值（换机/恢复后先核对）：

- keystore 文件 SHA-256：`38a6a3ae72db285d11be1e62d8ba2c045fe91f2efb3ef534b1d22131806c51df`
- 证书 SHA-256：`78d6d0e999f2ae4d0790ed09101dad3a68f287919f5a73a66a22f17f596b6661`
- alias：`etafork`（store 与 key 口令相同，PKCS12）

CI 的「验证并整理 APK」步骤用上面的证书指纹硬校验，任何换证书都会直接失败。
恢复机器后：把 keystore 放回 `/root/.dsh/keystore/eta-fork.jks`，口令写回
`~/.dsh/ACCOUNT.md`；GitHub Secrets 若丢失，用 `gh secret set` 或 API 重新写入
（keystore 做 base64，alias 与口令照上表）。

## 本仓库的补丁

上游同版本号 + 自有签名，功能上只加了下面这些，全部集中在 15 个文件里：

| 补丁 | 关键文件 |
| --- | --- |
| 语音浮层关闭后任务继续后台执行 | `agent/voice/EtaAssistantOverlayService.kt`（`runScope`、`cancelCurrentRun(keepInBackground)`） |
| 任务运行与浮层解耦、ASR 证书内置 APK | `agent/voice/LocalAsrBootstrap.kt`、`res/raw/eta_local_ca.crt`、`res/xml/network_security_config.xml` |
| ExecutionService 销毁时不 drain lease | `agent/runtime/AgentExecutionService.kt`（`onDestroy` 只 `close(emptyList())`） |
| 折叠屏四角圆角按实际半径绘制 | `agent/overlay/ui/AgentOverlayContent.kt`（`ScreenCornerRadii` 四角分别取半径） |
| 本地 ASR 自举 | `EtaApp.kt`（`LocalAsrBootstrap.ensure()`） |
| 签名基线（CI 证书硬校验） | `.github/workflows/android-release.yml`、`scripts/verify-signing.sh`、`scripts/rotate-signing.sh`、`scripts/apk-signer-info.py` |
| 应用内更新检查指向本仓库 Release | `data/update/AppUpdateChecker.kt` |
| 通知只刷关键节点（思考/调工具/流式回答统一显示「思考中」且不重复通知） | `agent/runtime/AgentExecutionService.kt`、`ExecutionNotificationContent.kt`（`toNotificationStatus()`） |

## 合入上游

```sh
bash scripts/sync-upstream.sh            # fetch 上游 main → 合并 → 校验版本标识
bash scripts/sync-upstream.sh --check    # 只比对版本，CI/本地随时可用
```

`github.com` 直连偶尔握手后卡住，脚本对 fetch 设了 `FETCH_TIMEOUT`（默认 45s），超时就换
`gh-proxy.com` 镜像重试；两个值都能用环境变量覆盖。

冲突处理原则：

1. **版本号、签名、构建配置冲突一律取上游**，本仓库只在自己的补丁文件里保留差异。
2. 补丁文件的冲突按「补丁语义」保留：例如 `AgentExecutionService.onDestroy` 里上游新增的
   `unregisterReceiver(lockStateHolder)` 要留，本仓库「不 drain」的语义也要留。
3. 合完立刻跑 `--check`：版本号没跟上上游就说明这次没合完。版本号在 `version.properties`，
   没跟上就 `git checkout upstream/main -- version.properties` 再提交。

合并后如果上游改了补丁依赖的 API（语音协议、overlay 渲染、lease 生命周期），先修补丁再发版；
上游的 `pr-check.yml` 会在 PR 上跑 lint + 单测 + Debug 构建；main 分支的 `android-release.yml`
会打包 Debug/Release APK（verify 只在标签上跑）。

## 版本漂移提醒

`.github/workflows/upstream-check.yml` 每周一 09:00 比对一次上游版本，漂移时开 issue
（标题 `上游 Eta 更新到 <versionName>/<versionCode>`），同版本只提醒一次。

## 发版

```sh
bash scripts/sync-upstream.sh           # 先合上游
git push origin main                    # 触发 Eta Build（verify + APK）
git tag v<上游 versionName> && git push origin v<上游 versionName>   # 标签必须等于 v<versionName>
```

标签构建会再跑一次 `draft-release`，在 Release 草稿里放 `Eta-v<versionName>.apk`；
手动发布后，App 内更新检查才会看到它。

推送注意：本机推 `github.com` 时大包会被中断（`GnuTLS recv error` / `Empty reply from server`），
必须先设 `git config http.postBuffer 1048576` 让 git 走分块传输；认证用 `~/.dsh/ACCOUNT.md`
里的 PAT（`https://x-access-token:<PAT>@github.com/AbelDuan/Eta.git`），不要把 token 写进 `.git/config` 长期留存。

## 换签名证书时的一次性处理（2027-01-01）

同包名换签名更新时，系统会对包自己声明的签名权限做重声明校验，报
`INSTALL_FAILED_DUPLICATE_PERMISSION`（`CONTROL_ACCESSIBILITY_PROTECTION` /
`CONTROL_ASSISTANT_SELECTION`，以及 AndroidX 注入的 `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`）。
当次做法：CI 产物用 apktool 解包，把两个自定义权限名（manifest 与 dex 常量同步、同长度改名为
`io.github.mangi.eta.forkpermxx.CONTROL_*`，并重算 dex 的 SHA-1/校验和）避开重声明，删掉 dex
里没用到的 `DYNAMIC_RECEIVER` 声明，再签名安装（跨签名校验由 CorePatch 的 bypass_verification 放行）。
这一次装上去之后就归新证书了，后续 CI 产物直接覆盖安装即可。
