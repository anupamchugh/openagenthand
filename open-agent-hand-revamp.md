# Open Agent Hand revamp plan (4 Dec 2026)

Goal: one app where your hand, eyes, head and body steer five agents, each finger shows its agent's state with real SwiftUI motion, the on-device model works through approved tools, and you approve from the app, a gesture or a Siri card. Nothing flashes.

## 1. What already exists (read on 4 Dec, nothing run)

| Place | What it has | State |
|---|---|---|
| `anupamchugh/openagenthand` (public, Apache-2.0), clone at `~/Desktop/worktrees/openagenthand-agentic` | Pinch to select an agent, robot Shadow Hand, offline Hello World, Python bridge feed, `ModalitySignal` (hand, face/eye, head, body → `AgentWorkflowCommand`), five roles with dormant skills and allowed tool names, proposal workflow, `AgentHandDynamicProfile`, Team Studio UI | `main` at `546cfdd` (PRs 1–3 merged). Clone is on `feat/friendly-agent-team-ui`, not `main`. |
| `origin/feat/superhero-face-onboarding` (same repo) | `DoubleBlinkDetector`, `HeadTurnDetector`, 3-step superhero onboarding, Jarvis HUD with Metal sparkles, confetti, robot replay | 3 commits, not merged |
| MirrorHand `feat/agent-hand` (private) | Same finger-per-agent idea, Research layout (HN, GitHub, Web), App Server and MacItWork watch, motion style picked by the on-device model, Mac window, UI journey test | 2 commits from 27 Nov, not merged; `main` has moved 1 commit |
| MirrorHand `main` | Gesture coach on `DynamicProfile` with `toolCallingMode(.required/.allowed)`, replay chat that rejects invented numbers, SiriCardKit card, HandKit One Euro smoothing | Shipped in repo |
| SpideyRadar (Halftone) | "Tingles": typed alerts for repos that need a look; proposals only; still radar | Local only, no remote |

Gaps:
- Fingers move with a hand-written `sin(time × tempo)`. There's no `phaseAnimator`, `keyframeAnimator` or spring motion anywhere.
- The model only picks a motion style. It doesn't call any powers.
- The same agent-hand idea exists twice (OpenAgentHand and MirrorHand).
- The superhero branch uses a pulsing ring and confetti. That breaks the no-flash rule (SpideyRadar `VISION.md` principle 5).

## 2. What to borrow

**Posha (countertop cooking robot).**
- It started as a robot arm. The arm was dropped because people didn't want something moving around the kitchen that was hard to clean.
- What's left is "load the pods, press go", with a camera that recognises the cooking stage and a live view in the app.
- Lessons for us:
  - The hand reports what's happening; it doesn't do the work. Agents do the work; the hand shows and steers.
  - Skills are pods: you load them on a finger, then press go.
  - Stage recognition becomes a live run view showing each agent's current stage. It's a calm timeline, not a feed of logs.

**SiriCardKit (krispuckett).**
- The card rules: one headline, at most four rows, buttons at the bottom.
- Snippets only support `Button(intent:)` and `Toggle(isOn:intent:)`.
- No `glassEffect` in a snippet; Siri's background is light.
- Lesson for us: a "Proposal waiting" Siri card with Approve and Not now buttons, built as `SnippetIntent` plus an `AppIntent` per button. MirrorHand already uses this pattern.

**murmur (krispuckett, MIT).**
- An AI presence orb with 6 states (idle, listening, thinking, responding, success, error).
- Its parameters blend between states and the clock carries over, so nothing jumps.
- Live `level`/`activity` signals; one haptic when a state starts.
- Lesson for us: drive each finger and the palm the same way. Map `AgentPhase` to a state, blend between states, and add one haptic on entry. Use murmur's orb in the palm for the coordinator. Check each glass style for flicker before using it.

## 3. The superhero design (an original hero, not a Marvel copy)

The repo is public, so: no Spider-Man name, mask, colours or web logo. Use your own hero; Halftone already has its own identity.

| Sense | Input (API) | Command | Where it lives |
|---|---|---|---|
| Palm power | Open hand held (Vision hand pose) | Arm the suit | `HandModalityGesture.openHandHold` (exists) |
| Finger summon | Thumb-to-finger pinch | Select that agent | `.pinch(role)` (exists) |
| Web throw (new) | Fast flick of the wrist toward a finger (wrist speed from joints; on screen, `DragGesture` velocity) | Hand the task from one agent to another | New `HandModalityGesture.flick(to:)` → the baton-pass tool |
| Fist | Closed fist | Stop the run | `.fistStop` (exists) |
| Eyes | Gaze dwell / double blink (ARKit face blendshapes) | Select / approve | `FaceEyeGesture`, `DoubleBlinkDetector` (branch) |
| Head | Nod / shake / turn | Approve / dismiss / step | `HeadPoseGesture` (exists) |
| Body | Arms raised / posture | Arm / approve / stop | `BodyMovementGesture` (exists) |
| Tingle (new) | Agent needs a look: failed, waiting on you, or a proposal ready | The finger stays in a held curl, gets a steady ring and one haptic | Ported from SpideyRadar's `Tingle`, never animated |

Safety rules:
- Every approve gesture still opens the evidence card first.
- No gesture can place an order or send anything (the Swiggy role already only drafts).
- Blink and gaze are optional and off by default.

## 4. The motion engine (replaces `sin()`)

| `AgentPhase` | SwiftUI API | Feel |
|---|---|---|
| working | `phaseAnimator([.reach, .curl, .reach])`, slow and repeating, **only when the user turns on "Animate fingers"**; it stops under Reduce Motion | Fingertip taps the way a hand thinks |
| waiting | Spring to a held half-curl, no loop | Patient |
| done | `keyframeAnimator`: small overshoot, then settle open (`SpringKeyframe`) | Release |
| failed | `keyframeAnimator`: one recoil (`CubicKeyframe`), then hold curled with a steady ring | Tingle, never a blink |
| handoff | Index finger to target finger via `KeyframeTimeline`, so the robot replay and haptic use the same curve | Web throw |
| palm orb | `MurmurView` state follows the coordinator | Presence |

Rules:
- One `KeyframeTimeline` per phase in `OpenAgentHandCore`, so Mac, iOS and replay share the same curves and tests can sample them.
- Under Reduce Motion: no loops, no particles, no pulse. The Jarvis `arcPulseRing` becomes a steady ring.

## 5. Apple Intelligence powers (Foundation Models, iOS/macOS 27)

- **One `DynamicProfile` per finger.** Each role's skill turns into `DynamicInstructions` plus real `Tool`s named from `allowedToolNames`.
- **Thumb (coordinator).** Has a `passBaton(to:)` tool, which is the baton-pass pattern from WWDC26 session 242. A web throw from the user calls the same tool.
- **Tool calls the model can't loop on.** Use `.toolCallingMode(.required)` for the first step, then `.disallowed` after `onToolCall`, the same as MirrorHand's coach.
- **The model only proposes.** Tools return an `AgentHandProposal` and never apply it; the user approves by gesture, button or Siri card.
- **Evaluations, one suite per role:**
  - Picks the right tool.
  - Invents no numbers (reuse MirrorHand's `ReplyCheck` idea).
  - Never confirms an order.
- **Private Cloud Compute** (`PrivateCloudComputeLanguageModel`) only for the Checkmate council's longer critiques, and only if you choose it.

## 6. Order of work

1. **Pick one home.** OpenAgentHand becomes the product. MirrorHand keeps the camera mirror and coach.
   - Port MirrorHand's Research layout and App Server watch into OpenAgentHand's `tools/bridge.py`, then delete MirrorHand's `feat/agent-hand` or leave it parked.
   - Your call: merging and deleting branches.
2. **Make the superhero branch safe, then land it.**
   - Swap the pulse ring for a steady ring.
   - Turn confetti and sparkles off by default and remove them under Reduce Motion.
   - Rebase onto `main`, run `swift test`, open a PR.
3. **Motion engine.** Build `FingerMotion` keyframe timelines with tests that sample values. Remove the `sin()` path. Add the murmur palm orb (SwiftPM, MIT).
4. **Senses router.** Add `flick(to:)`, port `Tingle`, and wire `DoubleBlinkDetector`/`HeadTurnDetector` into `ModalityCommandRouter` with debounce tests.
5. **AI powers.** Per-role profiles and tools, the baton-pass tool, and an Evaluations suite.
6. **Run view and Siri card.** A Posha-style stage timeline per agent, plus a "Proposal waiting" snippet with Approve/Not now intents.
7. **Proof.**
   - Simulator screenshots via Simlock.
   - Camera, face and Siri need a real iPhone.
   - Quote the `swift test` and xcresult counts.

Steps 3 and 4 touch different files and can run in parallel.
