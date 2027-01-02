package io.github.mangi.eta.agent.runtime

import io.github.mangi.eta.agent.overlay.AgentOverlayStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ExecutionNotificationStatusTest {
    @Test
    fun workingStatusesCollapseToSingleThinkingMilestone() {
        val working = listOf(
            AgentOverlayStatus.Reasoning,
            AgentOverlayStatus.GeneratingAnswer,
            AgentOverlayStatus.Continuing,
            AgentOverlayStatus.SupplementReceived,
            AgentOverlayStatus.Finishing,
            AgentOverlayStatus.Stopping,
            AgentOverlayStatus.RunningTool("terminal"),
            AgentOverlayStatus.HostedToolRunning("browser_use"),
        )
        for (status in working) {
            assertEquals(AgentOverlayStatus.Reasoning, status.toNotificationStatus())
        }
        assertNull((null as AgentOverlayStatus?).toNotificationStatus())
    }

    @Test
    fun keyMilestonesKeepTheirOwnStatus() {
        val milestones = listOf(
            AgentOverlayStatus.Paused,
            AgentOverlayStatus.ResultReady,
            AgentOverlayStatus.RunFailed,
            AgentOverlayStatus.Stopped,
            AgentOverlayStatus.ContinuationUnavailable,
        )
        for (status in milestones) {
            assertEquals(status, status.toNotificationStatus())
        }
    }
}
