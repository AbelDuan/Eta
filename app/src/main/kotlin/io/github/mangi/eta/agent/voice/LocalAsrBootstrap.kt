package io.github.mangi.eta.agent.voice

import android.util.Log
import java.net.InetSocketAddress
import java.net.Socket
import java.util.concurrent.atomic.AtomicLong
import kotlin.concurrent.thread

/**
 * 本地 ASR 常驻服务自举。
 *
 * 证书由 APK 自己信任（network_security_config 里 `@raw/eta_local_ca`），所以不再需要
 * KernelSU 模块往系统信任库挂 CA；识别服务本身仍跑在 Debian chroot 里（sherpa-onnx + SenseVoice），
 * 这里只负责在进程起来后发现 8443 没监听时，用 root 把它拉起来。
 */
internal object LocalAsrBootstrap {
    private const val HOST = "127.0.0.1"
    private const val PORT = 8443
    private const val SCRIPT = "/data/local/tmp/eta/start_asr.sh"
    private const val MIN_INTERVAL_MS = 5 * 60 * 1000L

    private val lastAttemptAt = AtomicLong(0)

    fun ensure() {
        thread(name = "eta-local-asr-bootstrap", isDaemon = true) {
            if (isServing()) return@thread
            val now = System.currentTimeMillis()
            val last = lastAttemptAt.get()
            if (now - last < MIN_INTERVAL_MS) return@thread
            if (!lastAttemptAt.compareAndSet(last, now)) return@thread
            runCatching {
                // 把当前主进程 PID 交给服务：Eta 消失后服务自行退出，不留后台孤儿
                val ownerPid = android.os.Process.myPid()
                ProcessBuilder("su", "-c", "sh $SCRIPT $ownerPid")
                    .redirectErrorStream(true)
                    .start()
                    .waitFor()
            }.onFailure { Log.w("EtaLocalAsr", "start local asr failed", it) }
        }
    }

    private fun isServing(): Boolean =
        runCatching {
            Socket().use { socket ->
                socket.connect(InetSocketAddress(HOST, PORT), 400)
            }
            true
        }.getOrDefault(false)
}
