import OpenAgentHandCore
import Testing

@Suite("FingerAgentSummary & Deterministic Plan")
struct FingerAgentSummaryTests {
    @Test("Failure state produces approval-gated action chips")
    func failureStateProducesApprovalChips() {
        let summary = FingerEventSummary(
            roleName: "Tester",
            stateLabel: "failed",
            recentDetails: ["swift test started", "1 test failed in FingerMotionTests"]
        )
        let plan = FingerAgentCoach.deterministicPlan(for: summary)
        #expect(plan.requiresExplicitApproval == true)
        #expect(plan.headline.contains("Tester"))
        #expect(plan.summary.contains("FingerMotionTests"))
        #expect(plan.suggestedChips.contains("Rerun command"))
    }

    @Test("Event digest caps to 20 entries and trims whitespace")
    func digestCapsEntries() {
        let raw = (1...25).map { "  event \($0)  " }
        let summary = FingerEventSummary(roleName: "Builder", stateLabel: "working", recentDetails: raw)
        #expect(summary.recentDetails.count == 20)
        #expect(summary.recentDetails.first == "event 6")
        #expect(summary.renderedDigest.contains("Finger role: Builder"))
    }
}
