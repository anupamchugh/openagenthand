# Robots and drones a hand can drive

Open Agent Hand turns hand shapes into typed commands that agents propose and a person approves.
This page surveys open robotics and drone projects that the same commands could drive from an
iPhone or a Mac, then ranks the drone projects this repository could build next.

Facts were read from each repository with `gh api` on 2026-12-04. "Last push" is GitHub's
`pushed_at`, which counts a push to any branch. Items marked *unverified* were not confirmed
against a primary source.

## How a phone or Mac reaches each project

| Project | Licence | Last push | Language | How the app would talk to it |
|---|---|---|---|---|
| [openrobokit/retargetingkit](https://github.com/openrobokit/retargetingkit) | MIT | 2026-11-06 | Python | Python process on a Mac; the app streams hand joints to it over WebSocket or UDP |
| [dexsuite/dex-retargeting](https://github.com/dexsuite/dex-retargeting) | MIT | 2025-08-21 | Python | Same pattern; its examples use the 21-point hand layout Vision also returns |
| [leap-hand/LEAP_Hand_API](https://github.com/leap-hand/LEAP_Hand_API) | CC BY-NC 4.0 | 2025-10-20 | C++ | Dynamixel servos on USB serial; a Mac process bridges, a phone cannot drive it directly |
| [google-deepmind/mujoco](https://github.com/google-deepmind/mujoco) | Apache-2.0 | 2026-12-03 | C++ | C library with a macOS build; community Swift binding [liuliu/swift-mujoco](https://github.com/liuliu/swift-mujoco) (BSD-3-Clause, 2025-07-24); iOS use *unverified* |
| [google-deepmind/mujoco_menagerie](https://github.com/google-deepmind/mujoco_menagerie) | per model (Shadow Hand: Apache-2.0) | 2026-12-03 | model files | Asset source; this app's `ShadowHand.usdz` is converted from `shadow_hand` |
| Tello SDK 2.0 via [damiafuentes/DJITelloPy](https://github.com/damiafuentes/DJITelloPy) | MIT | 2025-01-27 | Python | Plain-text UDP: commands to 192.168.10.1:8889, state on 8890, H.264 video on 11111; `NWConnection` is enough on iOS |
| [liuxuan30/TelloSwift](https://github.com/liuxuan30/TelloSwift) | Apache-2.0 | 2026-06-23 | Swift | Swift Tello client on SwiftNIO, iOS and macOS |
| [bitcraze/crazyflie-firmware](https://github.com/bitcraze/crazyflie-firmware) | GPL-3.0 | 2026-12-02 | C | Talk to it over the air; don't link its code |
| [bitcraze/crazyflie-lib-python](https://github.com/bitcraze/crazyflie-lib-python) | GPL-2.0 | 2026-12-03 | Python | Crazyradio USB dongle, USB, serial, UDP or TCP from a Mac |
| [bitcraze/crazyflie2-ios-client](https://github.com/bitcraze/crazyflie2-ios-client) | none detected | 2026-11-19 | Swift | Bluetooth LE with CoreBluetooth: service `00000201-1C7F-4F9E-947B-43B7C00A9A08`, carrying Crazyflie's CRTP packets |
| [PX4/PX4-Autopilot](https://github.com/PX4/PX4-Autopilot) | BSD-3-Clause | 2026-12-03 | C++ | MAVLink over UDP: 14540 for offboard programs, 14550 for ground stations; SITL with Gazebo |
| [ArduPilot/ardupilot](https://github.com/ArduPilot/ardupilot) | GPL-3.0 | 2026-12-03 | C++ | MAVLink over UDP 14550/14551 from `sim_vehicle.py` SITL |
| [mavlink/mavlink](https://github.com/mavlink/mavlink) | LGPL-3.0 generator, MIT generated code | — | Python | The message set; generated C or Swift message code can be embedded |
| [mavlink/MAVSDK](https://github.com/mavlink/MAVSDK) | BSD-3-Clause | active | C++ | gRPC to `mavsdk_server`, which speaks MAVLink to UDP 14540 |
| [mavlink/MAVSDK-Swift](https://github.com/mavlink/MAVSDK-Swift) | BSD-3-Clause | last release 1.2.0, 2023-10-11 | Swift | Exists but is effectively unmaintained; a small Swift MAVLink-over-UDP sender may be simpler |
| [ros2/ros2](https://github.com/ros2/ros2) with [RobotWebTools/rosbridge_suite](https://github.com/RobotWebTools/rosbridge_suite) | rosbridge: BSD-3-Clause | 2026-12-03 | C++ / Python | JSON over WebSocket on port 9090 (`publish`, `subscribe`, `call_service`) with `URLSessionWebSocketTask`; no official Swift client |

Licence notes: run the LEAP Hand API, Crazyflie libraries and ArduPilot as separate processes or
devices and talk to them over the wire, so none of their code enters this Apache-2.0 app.

## Gesture and language-model drone projects

| Project | Licence | Last push | Language | What it shows |
|---|---|---|---|---|
| [typefly/TypeFly](https://github.com/typefly/TypeFly) | Apache-2.0 | 2026-07-08 | Python | A language model writes plans from registered robot skills; the closest idea to "each finger is an agent" |
| [kinivi/tello-gesture-control](https://github.com/kinivi/tello-gesture-control) | Apache-2.0 | 2023-08-29 | Python | MediaPipe hand shapes flying a Tello over UDP; direct prior art |
| [microsoft/PromptCraft-Robotics](https://github.com/microsoft/PromptCraft-Robotics) | MIT | 2024-01-20 | Python | Chat-model prompts driving the AirSim simulator and a Tello |
| [nasa-jpl/rosa](https://github.com/nasa-jpl/rosa) | Apache-2.0 | 2026-11-18 | Python | A LangChain agent for ROS 1 and 2; pairs with rosbridge |
| [0xKoda/drone-mcp](https://github.com/0xKoda/drone-mcp) | none | 2025-04-09 | Python | An MCP server that drives a Tello over UDP |
| [Robotics-STAR-Lab/OnFly](https://github.com/Robotics-STAR-Lab/OnFly) | none | 2026-03-14 | — | Research on onboard navigation from language and vision |

## Apple's own options

- **Vision hand pose** (`VNDetectHumanHandPoseRequest`, iOS 14+, macOS 11+) is what this app uses
  today, in `Sources/OpenAgentHandCore/HandDetector.swift`. Sample:
  [Detecting Hand Poses with Vision](https://developer.apple.com/documentation/vision/detecting-hand-poses-with-vision).
- **RealityKit physics** (`PhysicsBodyComponent`, `CollisionComponent`) runs on iOS and macOS, so a
  local physics sim is possible. Sample:
  [Configuring Collision in RealityKit](https://developer.apple.com/documentation/realitykit/configuring-collision-in-realitykit);
  [Simulating physics joints in your RealityKit app](https://developer.apple.com/documentation/realitykit/simulating-physics-joints-in-your-realitykit-app)
  (platforms *unverified*).
- **ARKit hand tracking** (`HandTrackingProvider`) is visionOS only. Samples:
  [Tracking and visualizing hand movement](https://developer.apple.com/documentation/visionos/tracking-and-visualizing-hand-movement),
  [Happy Beam](https://developer.apple.com/documentation/visionos/happybeam),
  [Manipulating entities with solid collisions](https://developer.apple.com/documentation/visionos/manipulating-entities-with-solid-collisions).
  A native visionOS target would get full 3D hand joints instead of 2D image points.
- **WWDC sessions:** WWDC23 10082 (hand tracking with fingertip colliders), WWDC24 10100 (hand
  anchors at display rate with prediction), WWDC25 287 (`ManipulationComponent` with physics).

## Drone MVPs, ranked

Every MVP below keeps the same safety contract the simulator already enforces in code:

- **Take-off only from a button.** No gesture or plan can lift a craft (`DroneFleet.takeOff`).
- **Stop gesture.** A fist halts every craft at once and fires faster than any other gesture;
  after a stop only open palm, land or return home resumes.
- **Watchdog.** If no hand is seen for 0.5 s, every moving craft hovers (`DroneWatchdog`).
- **Approval.** An agent's flight plan is typed commands only, cannot contain take-off or stop,
  must end each craft hovering, landed or home, and runs only after the person approves it.
- **Geofence.** A ceiling and a tether radius from each craft's home pad.
- **Local law.** Check the rules where you fly before any real flight. Many places treat craft
  under 250 g more lightly, but registration, line-of-sight, no-fly zones and indoor rules differ
  by country.

| Rank | MVP | Hardware cost | What a minimal version needs |
|---|---|---|---|
| 1 | **Simulated fleet** (built: `App/Fleet/`) | none | RealityKit scene, typed `DroneCommand`, gesture router, watchdog, `SimulatedDroneLink`, plan validation |
| 2 | **PX4 SITL over MAVLink** | none (a Mac running PX4 SITL) | A `MAVLinkDroneLink` that sends offboard setpoints to UDP 14540; heartbeat both ways; map hover to position hold and stop to hold mode; a second watchdog that holds if the app's heartbeat stops |
| 3 | **ROS 2 sim via rosbridge** | none | A `RosbridgeDroneLink` publishing `geometry_msgs/Twist` over WebSocket 9090 to a Gazebo drone; same watchdog, plus a ROS-side timeout node |
| 4 | **Tello indoors** | about US$100 used or new where still sold; net enclosure | A `TelloDroneLink`: `command` once, `takeoff` from the button only, movement as short `rc a b c d` bursts at low speed, `stop` for the fist; keep-alive under the ~15 s auto-land; Local Network permission; fly in a netted room |
| 5 | **Crazyflie indoors** | about US$200–250 for a Crazyflie 2.1 kit (check Bitcraze's shop) | A CoreBluetooth `CrazyflieDroneLink` sending CRTP setpoints; a positioning deck (Flow or Lighthouse) for real hover; commander watchdog on the craft as well as in the app |

The `DroneLink` protocol in `Sources/OpenAgentHandCore/DroneLink.swift` is the seam: each MVP
from 2 onward is one new conforming type. None of them exists yet, and nothing in this repository
sends packets to real hardware.
