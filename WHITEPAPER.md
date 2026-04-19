# The Mimic: Autonomous Cross-Platform Behavioral Implant Framework

Independent Security Research
April 2026

---

## Abstract

Modern endpoint detection relies on behavioral anomaly detection to identify post-exploitation activity. We present The Mimic, a cross-platform implant framework spanning Windows, Android, and iOS that defeats behavioral analysis by constructing a statistical model of the legitimate user's activity and constraining all offensive operations within that model's parameters. The framework introduces an autonomous decision engine that profiles the target environment, classifies the machine's operational role, selects an appropriate mission template, and executes credential harvesting, data exfiltration, and persistent access without operator intervention.

We demonstrate the framework across three platform implementations: a Windows implant with native C++ components (indirect syscalls, BYOVD EDR neutralization, Ekko sleep obfuscation), an Android implant leveraging Accessibility Service for device-wide control, and an iOS implant using a JavaScript-only architecture that avoids Apple's Secure Page Table Monitor. Five zero-click and one-click delivery vectors are included, exploiting vulnerabilities in Apple ImageIO, Dolby audio processing, Samsung's Quram codec, and the DarkSword exploit chain.

The Android APK was tested on a stock Android 16 device where it evaded Google Play Protect detection for 9+ days. The finding was disclosed to Google via the Vulnerability Reward Program (Issue Tracker #502802174). Google classified it as "Working As Intended." The appeal was denied.

We describe the full architecture, present empirical detection gap results, discuss the vendor response, and propose detection approaches that address the specific evasion model across all three platforms.

**Keywords:** behavioral evasion, autonomous implant, adaptive targeting, traffic shaping, process parasitism, accessibility abuse, Play Protect evasion, zero-click exploitation

---

## 1. Introduction

The arms race between offensive tooling and endpoint defense has followed a predictable escalation pattern. Signature-based detection drove the development of polymorphic payloads. Heuristic analysis drove the adoption of living-off-the-land techniques. Most recently, behavioral anomaly detection -- the identification of statistical outliers in process behavior, network traffic, and user activity -- has become the dominant detection paradigm in enterprise EDR solutions and mobile security products.

The implicit assumption underlying behavioral detection is that adversary activity is *distinguishable* from legitimate user activity. We challenge this assumption directly, across three major operating system platforms.

The Mimic is a proof-of-concept framework built on a simple thesis: **if the implant first learns what "normal" looks like, it can constrain its operations to be statistically indistinguishable from the user it is impersonating.** Rather than evading specific detection signatures, The Mimic evades the *concept* of anomaly detection itself by ensuring no anomaly exists to detect.

Additionally, we introduce the concept of an *autonomous targeting brain* -- a decision engine that replaces the traditional operator-driven command loop with environmental assessment and adaptive mission selection. The implant does not need to be told what is valuable on a given machine. It determines this independently.

### 1.1 Contributions

This paper makes the following contributions:

1. **Cross-platform behavioral evasion**: A profiling system that builds statistical models of user activity and gates all implant operations within those models, implemented for Windows, Android, and iOS.

2. **Autonomous target assessment**: A classification engine that profiles the target's operational role and executes an appropriate mission without operator input, with platform-specific variants for desktop and mobile.

3. **Process parasitism (Windows)**: An injection strategy where the implant never maintains its own process, migrating between the user's active foreground applications.

4. **Accessibility Service exploitation (Android)**: A comprehensive demonstration of how Android's Accessibility framework provides device-wide control that is functionally equivalent to kernel-level access, using only a legitimate system API.

5. **JavaScript-only iOS implant**: An implant architecture that avoids Apple's SPTM, code signing, and MIE protections by operating entirely within the JavaScriptCore execution context.

6. **Native evasion engineering (C++)**: Production-grade implementations of indirect syscalls, BYOVD driver exploitation, sleep obfuscation, and kernel callback removal.

7. **Five exploit delivery vectors**: Functional crafters for CVE-2025-43300 (Apple ImageIO), CVE-2025-54957 (Dolby RCE), CVE-2025-21042 (Samsung Quram), plus the full DarkSword exploit chain and Aladdin malvertising framework.

8. **Empirical Play Protect evasion**: Documented 9-day undetected dwell on a stock Android 16 device with Google Play Protect enabled.

9. **Vendor disclosure results**: Complete timeline of Google VRP engagement and the "Working As Intended" classification.

### 1.2 Ethical Considerations

This work was conducted as independent security research to advance understanding of adversary capabilities and inform defensive strategy. The Android implant was tested exclusively on the researcher's personal device. All other testing was performed in controlled environments. The techniques described individually exist in documented offensive tooling and academic literature; the contribution is their integration into a coherent cross-platform evasion model.

The framework was disclosed to Google via the Vulnerability Reward Program before public release. Google's determination that the Play Protect detection gap is "Working As Intended" represents their assessment that the behavior documented here falls within expected parameters for their security product.

---

## 2. Threat Model and Assumptions

### 2.1 Attacker Model

We assume an attacker who has achieved initial code execution on a target device through any standard vector: phishing, supply chain compromise, drive-by exploit, physical access, or zero-click exploitation. The attacker's goal is persistent access, credential theft, and data exfiltration while avoiding detection by:

- Endpoint Detection and Response (EDR) agents (Windows)
- Mobile security products (Android: Play Protect, Zimperium, Lookout; iOS: iVerify)
- Network traffic analysis / IDS
- Security Operations Center (SOC) analysts
- Digital forensic examiners

### 2.2 Defender Model

**Windows:** A well-resourced enterprise operating commercial EDR (CrowdStrike Falcon, Microsoft Defender for Endpoint, SentinelOne), network monitoring with DNS inspection, active threat hunting, and standard forensic tooling.

**Android:** A consumer device running stock Android with Google Play Protect enabled, representing the default security posture of approximately 3 billion active Android devices.

**iOS:** A consumer device running current iOS with standard protections (SPTM, PPL, PAC, MIE on supported hardware). Optional Lockdown Mode is detected and avoided.

### 2.3 Key Assumption

The critical assumption is that behavioral detection systems define "anomalous" relative to a baseline of "normal." If an adversary can operate *within* the normal baseline, the detection model has no signal to trigger on. This assumption holds for any system that relies on statistical deviation as a detection primitive, whether on desktop or mobile.

---

## 3. Architecture

The Mimic is organized into platform-specific implant modules, shared mobile components, a unified C2 infrastructure, and a delivery subsystem.

```
                        ┌──────────────────────────────────────┐
                        │            C2 SERVER                 │
                        │   Flask + SQLite + Web Dashboard     │
                        │   /dns-query  /api/v1/*  /dashboard  │
                        └──────────┬───────────────────────────┘
                                   │
            ┌──────────────────────┼───────────────────────┐
            │                      │                       │
   ┌────────┴────────┐   ┌────────┴────────┐   ┌─────────┴────────┐
   │    WINDOWS       │   │     ANDROID      │   │       iOS        │
   │                  │   │                  │   │                  │
   │ Profiler         │   │ A11y Service     │   │ JS Implant       │
   │ Brain            │   │ Mobile Brain     │   │  (3 variants)    │
   │ Parasite         │   │ Mobile Core      │   │ Native Bridge    │
   │ C2 Shaper        │   │ GPS Intel        │   │ BCM4387 Persist  │
   │ Ghost Storage    │   │ Harvest          │   │                  │
   │ Orchestrator     │   │ FCM C2           │   │ Delivery:        │
   │ Lateral          │   │ Persist (3-tier) │   │  DarkSword       │
   │ Dropper          │   │                  │   │  ImageIO DNG     │
   │                  │   │ Delivery:        │   │  Aladdin         │
   │ C++ Native:      │   │  Dolby RCE       │   │                  │
   │  Indirect Syscall│   │  Samsung DNG     │   └──────────────────┘
   │  BYOVD/DKOM      │   │  Aladdin         │
   │  Ekko Sleep      │   │                  │
   │  Stack Spoof     │   └──────────────────┘
   │  Module Stomp    │
   └──────────────────┘
```

**Figure 1.** System architecture. Three platform-specific implant stacks communicate with a unified Flask-based C2 server. Each platform implements the behavioral envelope concept through platform-appropriate mechanisms.

### 3.1 Module Inventory

**Windows (16 modules, ~400 KB source)**

| Module | Language | Size | Role |
|--------|----------|------|------|
| mimic_profiler.py | Python | 10.6 KB | Behavioral learning |
| mimic_brain.py | Python | 52.9 KB | Autonomous targeting + capabilities |
| mimic_parasite.py | Python | 12.4 KB | Process injection and migration |
| mimic_c2_shaper.py | Python | 13.8 KB | Traffic-shaped DoH C2 |
| mimic_ghost_storage.py | Python | 10.1 KB | ADS storage + counter-forensics |
| mimic_orchestrator.py | Python | 15.9 KB | Lifecycle management |
| mimic_lateral.py | Python | 14.5 KB | Lateral movement |
| dropper_v2.py | Python | 20.9 KB | Multi-stage dropper |
| mimic.h | C++ | 9.4 KB | Core header + config |
| mimic_main.cpp | C++ | 13.1 KB | Entry + orchestrator |
| mimic_brain.cpp | C++ | 32.9 KB | Brain port |
| mimic_c2.cpp | C++ | 13.5 KB | C2 port |
| mimic_ghost.cpp | C++ | 6.4 KB | ADS port |
| mimic_parasite.cpp | C++ | 10.4 KB | Injection port |
| mimic_profiler.cpp | C++ | 10.1 KB | Profiler port |
| mimic_rootkit_v2.cpp | C++ | 14.0 KB | BYOVD + DKOM |
| mimic_syscalls_v2.h | C++ | 17.5 KB | Indirect syscalls + evasion suite |

**Android (9 modules, ~140 KB source + APK build)**

| Module | Language | Size | Role |
|--------|----------|------|------|
| MimicAccessibilityService.java | Java | 27.1 KB | A11y god mode |
| MimicForegroundService.java | Java | 13.3 KB | GPS, camera, mic |
| MimicFCMService.java | Java | 4.8 KB | FCM C2 polling |
| MimicExfilService.java | Java | ~4 KB | Data exfiltration |
| mimic_android_a11y.py | Python | 19.7 KB | A11y logic |
| mimic_android_persist.py | Python | 20.4 KB | 3-tier persistence |
| mimic_android_orchestrator.py | Python | 11.4 KB | Lifecycle manager |

**iOS (3 modules, ~72 KB source)**

| Module | Language | Size | Role |
|--------|----------|------|------|
| mimic_ios_implant.js | JavaScript | 26.8 KB | JS implant (3 variants) |
| mimic_native_bridge.m | Obj-C | 17.6 KB | Native API bridge |
| mimic_ios_persist.py | Python | 27.5 KB | 3-tier persistence + BCM4387 |

**Shared Mobile (5 modules, ~150 KB source)**

| Module | Language | Size | Role |
|--------|----------|------|------|
| mimic_mobile_core.py | Python | 25.2 KB | Behavioral envelope, crypto, anti-analysis |
| mimic_mobile_brain.py | Python | 34.9 KB | Autonomous mobile targeting |
| mimic_mobile_c2.py | Python | 25.1 KB | Multi-channel C2 |
| mimic_mobile_gps.py | Python | 28.5 KB | GPS, geofencing, movement analysis |
| mimic_mobile_harvest.py | Python | 36.7 KB | Cross-platform credential harvesting |

**Delivery (17 files, ~2.4 MB source)**

| Component | Size | Role |
|-----------|------|------|
| imageio_dng_craft.py | 12.4 KB | CVE-2025-43300 Apple ImageIO |
| dolby_rce_craft.py | 16.3 KB | CVE-2025-54957 Dolby RCE |
| samsung_dng_craft.py | 11.6 KB | CVE-2025-21042 Samsung Quram |
| darksword/ (10 files) | 2.3 MB | iOS 18.4-18.7.2 full chain |
| scudo/ (4 files) | 12 KB | Scudo heap exploitation |
| exploit_server.py | 16 KB | Dynamic payload generation |
| mimic_delivery.py | 32.1 KB | Delivery orchestrator |

---

## 4. Behavioral Envelope Evasion

### 4.1 The Profiling Phase

Upon initial execution, The Mimic enters a learning phase during which it performs no offensive operations. On Windows, this phase is 48 hours. On mobile, it adapts to the data collection rate but typically requires 24-72 hours of passive observation.

During the learning phase, the Profiler collects:

**Temporal activity distribution.** User idle time is sampled at regular intervals to build per-hour activity histograms. On Windows, `GetLastInputInfo()` is polled every 5 minutes. On Android, screen-on/off broadcasts and Accessibility events serve the same function. This produces a 24-slot model of when the user is typically active.

**Keystroke dynamics (Windows).** `GetAsyncKeyState()` polling at 50ms intervals records inter-key timing intervals -- not keystrokes themselves, only the statistical distribution of timing. This produces a typing rhythm fingerprint.

**Application usage patterns.** The foreground application is sampled every 5 minutes. On Windows, via `GetForegroundWindow()` and `GetModuleFileNameExW()`. On Android, via Accessibility Service `TYPE_WINDOW_STATE_CHANGED` events. Executable/package names are accumulated into a usage distribution.

**Network baseline (Windows).** Active TCP connections are counted hourly via `netstat` output parsing, producing a per-hour connection count distribution.

**Location patterns (Android).** GPS coordinates, WiFi BSSIDs, and cell tower IDs are logged to build a spatial model of the user's routine: home, work, commute routes, frequently visited locations.

### 4.2 The Normal Window Function

After the learning phase, all implant operations are gated by a platform-specific normal-window check:

**Windows `is_normal_window()`:** Evaluates three conditions: (1) Is the current hour one during which the user is typically active? (2) Is the user currently at the keyboard (idle time < 5 minutes)? (3) Is the current idle duration within 2 standard deviations of the learned distribution for this hour? All three must be satisfied.

**Android behavioral envelope:** Evaluates: (1) Is the screen on? (2) Is the device in a learned location? (3) Is the current time within learned active hours? (4) Is the battery level sufficient? The envelope adapts: if the user is at a "work" location, only work-appropriate harvesting occurs. At "home," broader collection is permitted.

**iOS beacon timing:** The JS implant adjusts its beacon interval based on learned device usage patterns. During periods of heavy use, beacons blend with legitimate HTTPS traffic. During idle periods, the implant goes silent.

### 4.3 Implications for Behavioral Detection

EDR and mobile security engines flag activity that deviates from baseline. The Mimic produces no deviations because it operates exclusively within the learned baseline. The behavioral detection model requires *deviation* to generate an alert. When there is no deviation, there is no alert.

On mobile, this is compounded by the platform's inherent limitations: Android security products cannot inspect other apps' memory, cannot intercept system-level API calls, and cannot monitor Accessibility Service internals. They are limited to analyzing app behavior at the permission and network level -- exactly the layers The Mimic blends into.

---

## 5. Autonomous Target Assessment

### 5.1 Desktop Machine Classification

The Brain module performs target assessment through five signal categories:

**Running processes** (weight: 3x). Process list enumerated and matched against role-specific signatures. Visual Studio Code, Docker, and Git indicate developer. Outlook and Teams indicate corporate. QuickBooks indicates finance.

**Installed software** (weight: 1x). Windows registry uninstall keys enumerated and keyword-matched.

**Directory structure** (weight: 0.5x). User profile scanned for role-specific directories: `.ssh`, `.git`, `node_modules` (developer); `OneDrive`, `SharePoint` (corporate); `.kube`, `.aws` (sysadmin).

**File type distribution** (weight: 0.3x). Documents, Desktop, and Downloads sampled for extension distribution.

**Infrastructure signals** (weight: 2-5x). Domain membership, cloud credential files, admin tool presence.

### 5.2 Mobile Device Classification

The mobile Brain performs analogous classification using mobile-specific signals:

**Installed packages** (weight: 3x). Package list matched against categories: enterprise (Slack, Teams, Salesforce), finance (banking apps, crypto wallets), developer (terminal, IDE), high-value target (government apps, military apps).

**Account presence** (weight: 2x). Google Workspace vs. personal Gmail, enterprise MDM enrollment, VPN configurations.

**Device characteristics** (weight: 1x). Corporate-provisioned vs. personal device, Knox enrollment status, device admin presence.

**Location context** (weight: 2x). Is the device frequently at corporate campuses? Government buildings? Financial district? Location patterns inform target classification.

### 5.3 Mission Templates

Based on classification, the Brain selects platform-appropriate harvesting priorities:

| Machine Type | Desktop Priority | Mobile Priority |
|---|---|---|
| Developer | SSH keys, cloud tokens, .env, git creds | Source code repos, API tokens, CI/CD creds |
| Corporate | Browser logins, session cookies, documents | Email, calendar, contacts, Slack/Teams DMs |
| Finance | Banking creds, tax docs, crypto wallets | Banking app sessions, TOTP seeds, payment data |
| Sysadmin | SSH keys, RDP files, cloud consoles | VPN configs, admin app tokens, MFA seeds |
| Personal | Browser logins, WiFi, crypto | Photos, messages, contacts, location history |

### 5.4 Autonomous vs. Operator-Driven

Traditional frameworks (Cobalt Strike, Sliver, Mythic) require an operator to enumerate, decide, and command. The Brain eliminates this dependency. Within seconds of activation, it has classified the target, selected a mission, and begun executing. The operator's role shifts from directing to reviewing.

On mobile, this autonomy is particularly significant: the implant can harvest a TOTP code the instant it appears in an authenticator app notification, before the user dismisses it. An operator-driven framework would miss this 10-second window.

---

## 6. Windows: Process Parasitism

### 6.1 Motivation

A dedicated implant process is a primary detection signal. EDR systems track process creation, parent-child relationships, process reputation, and module loading. Any unfamiliar process or suspicious lineage generates high-confidence alerts.

The Mimic never creates a process.

### 6.2 Injection Strategy

The Parasite module uses two injection techniques:

**APC Injection (primary).** Memory allocated via `VirtualAllocEx()`, payload written via `WriteProcessMemory()`, execution triggered via `QueueUserAPC()` on an alertable thread.

**Thread Context Hijacking (fallback).** Target thread suspended, context retrieved, RIP redirected to injected code, thread resumed. Original RIP restored upon completion.

### 6.3 Migration

The Parasite follows the user's foreground application, checking every 2 seconds via `GetForegroundWindow()`. When the foreground process changes, the Parasite frees its allocation in the old host and injects into the new one. The implant is always inside whichever application the user is actively using -- Chrome, Outlook, VS Code, Excel.

Protected system processes (`csrss.exe`, `lsass.exe`, `svchost.exe`, `dwm.exe`) are excluded.

---

## 7. Windows: Native Evasion Engineering (C++)

### 7.1 Indirect Syscalls

Standard syscall techniques (Hell's Gate, Halo's Gate) execute the `syscall` instruction from attacker-controlled memory. This produces a return address outside `ntdll.dll`, which is trivially detected by `InstrumentationCallback` monitoring and stack walking.

The Mimic's indirect syscall implementation finds the `syscall; ret` gadget *inside* `ntdll.dll` and JMPs to it. The return address on the stack points into ntdll, indistinguishable from a legitimate API call.

```
Standard (detected):    call NtAllocateVirtualMemory → syscall from 0x7FF... (our code)
Mimic (clean):          JMP to ntdll!0x7FFE... → syscall; ret → looks like ntdll called it
```

System Service Numbers (SSNs) are resolved by walking ntdll exports and locating the `mov eax, SSN` pattern preceding each syscall stub. The gadget address is located by scanning ntdll's `.text` section for the `0F 05 C3` byte sequence (`syscall; ret`).

### 7.2 BYOVD EDR Neutralization

The Mimic loads a legitimately signed vulnerable driver (`wsftprm.sys`, signed by a trusted CA) to gain kernel-level access. This Bring Your Own Vulnerable Driver approach exploits a driver with an exposed IOCTL that allows arbitrary kernel memory read/write.

Once kernel access is established:

1. **Process termination.** EDR agent processes are terminated via kernel-level `ZwTerminateProcess` calls that bypass user-mode protections.
2. **Callback removal (DKOM).** The kernel's notification callback arrays (`PspCreateProcessNotifyRoutine`, `PspCreateThreadNotifyRoutine`, `PspLoadImageNotifyRoutine`) are walked and entries belonging to the EDR driver are NULLed out. The EDR driver remains loaded but receives no notifications.
3. **Minifilter detachment.** EDR filesystem minifilter callbacks are unregistered, preventing file-access monitoring.

Target list includes CrowdStrike, SentinelOne, Microsoft Defender, Carbon Black, Tanium, Trellix, Cylance, and Elastic.

### 7.3 Ekko Sleep Obfuscation

During idle periods, the implant's `.text` section is encrypted in-place using RC4 via `SystemFunction032` (an undocumented ntdll export). The memory region is set to `PAGE_READWRITE` (non-executable) during sleep, defeating memory scanners that look for executable code in unexpected regions.

The implementation uses timer queue callbacks to orchestrate the sleep:

1. Queue callback 1: Capture current thread context
2. Queue callback 2: Call `VirtualProtect` to set `.text` to RW
3. Queue callback 3: Call `SystemFunction032` to RC4-encrypt `.text`
4. Queue callback 4: Wait (sleep duration)
5. Queue callback 5: Call `SystemFunction032` to decrypt
6. Queue callback 6: Call `VirtualProtect` to restore RX
7. Queue callback 7: Set event to resume execution

All callbacks execute in the context of the NT thread pool, producing clean stack traces.

### 7.4 Patchless AMSI Bypass

Rather than patching `AmsiScanBuffer` in memory (which is itself detectable via integrity checks), the Mimic sets a hardware breakpoint (DR0-DR3) on the `AmsiScanBuffer` entry point. When the breakpoint fires, the Vectored Exception Handler modifies the return value register (RAX) to indicate "clean scan result" and resumes execution. No memory is modified, defeating AMSI integrity monitoring.

### 7.5 ETW Blinding

`EtwEventWrite` is patched to `xor rax, rax; ret` (6 bytes), causing all ETW event generation to silently succeed without producing events. This blinds .NET, PowerShell, and Threat Intelligence ETW providers.

### 7.6 Stack Spoofing

During API calls, the return address chain is spoofed to point into legitimate `kernel32.dll` frames. EDR stack-walking sees a call chain that originates from kernel32, not from injected code.

### 7.7 Module Stomping

The implant's code is written over the `.text` section of a legitimate, already-loaded DLL. Memory analysis tools see executable code in a region that is "backed" by a legitimate module on disk. The backing DLL is chosen from low-profile system DLLs that are loaded but rarely called.

---

## 8. Traffic-Shaped Command and Control

### 8.1 Windows: DNS-over-HTTPS

The Mimic uses DoH for C2 communication. Beacons are sent as POST requests to `https://cloudflare-dns.com/dns-query` or `https://dns.google/dns-query` with `Content-Type: application/dns-message`. The payload is a valid DNS wire-format query for a TXT record under the operator's domain.

**Traffic shaping.** Beacon interval is calculated dynamically from the user's learned network profile:

```
target_beacons_per_hour = user_mean_connections[current_hour] * 0.05
beacon_interval = 3600 / target_beacons_per_hour * jitter(0.8, 1.2)
```

At 3 AM, when the user has 0 connections, the implant does not beacon at all.

**Exfiltration pacing.** Data is sent in burst patterns mimicking web page loads: 3-7 requests with 50-200ms delays, followed by quiet periods.

### 8.2 Android: Multi-Channel C2

The Android implant uses four C2 channels:

1. **Firebase Cloud Messaging (FCM).** C2 commands delivered as push notifications through Google's own infrastructure. From the network perspective, this is standard Google traffic to `fcm.googleapis.com`. Indistinguishable from any app receiving push notifications.

2. **DNS-over-HTTPS.** Same mechanism as Windows, using the system's DoH configuration.

3. **WebSocket.** Persistent connection for real-time tasking, disguised as chat app traffic.

4. **HTTPS polling.** Fallback to standard HTTPS GET/POST, shaped to look like app update checks.

Channel selection is automatic based on network conditions and stealth requirements. FCM is preferred because it traverses corporate firewalls and mobile security products without inspection.

### 8.3 iOS: HTTPS Beacon

The JS implant beacons via standard HTTPS fetch() calls. Traffic is routed through legitimate CDN infrastructure (Cloudflare, Azure Front Door) making the C2 domain indistinguishable from any other cloud-hosted service.

---

## 9. Windows: Ghost Storage and Counter-Forensics

### 9.1 NTFS Alternate Data Streams

All persistent data is stored in NTFS ADS attached to existing system files. ADS are invisible to Windows Explorer, `dir` without `/r`, and many forensic triage tools in default configuration.

Stream names are chosen to resemble legitimate Windows metadata:
- `NTUSER.DAT:Zone.Identifier.bak`
- `TranscodedWallpaper:SyncEngineDatabase.bak`
- `WebCacheV01.dat:IconCache.bak`

### 9.2 Machine-Bound Encryption

Stored data is encrypted using SHA-256 of the concatenation of the C: drive volume serial number, computer name, and username. No key is stored on disk. The key is deterministically regenerated on the target machine.

### 9.3 Active Forensic Misdirection

When forensic tools are detected via process enumeration, The Mimic generates decoy connections to legitimate Microsoft endpoints and creates synthetic prefetch files. Each false lead consumes analyst time.

---

## 10. Android: Accessibility Service Exploitation

### 10.1 The Accessibility God Mode

Android's Accessibility Service API was designed to assist users with disabilities. It provides:

- Full visibility into all on-screen content across all apps
- Ability to perform gestures (taps, swipes) on behalf of the user
- Notification interception
- Window state change monitoring
- Screenshot capture (Android 11+)

These capabilities, when combined, provide device-wide control that is functionally equivalent to root access but requires only a single user-granted permission. The Mimic's `MimicAccessibilityService` exploits this to implement:

**Keylogging.** Every `TYPE_VIEW_TEXT_CHANGED` event is captured, providing real-time visibility into all text input across all applications. Package name, view ID, timestamp, and text content are logged.

**Screen content reading.** The full accessibility node tree is traversed to extract all visible text from any application. This operates at the semantic level (reading actual text content) rather than pixel level, providing structured data extraction.

**Permission auto-granting.** When a permission dialog appears (detected by package name matching against `com.android.permissioncontroller` and variants), the service automatically locates and clicks "Allow" buttons via gesture injection. This allows the implant to silently grant itself all requested permissions.

**2FA/TOTP interception.** Notifications are monitored for OTP patterns (`\b\d{6,8}\b`). Authenticator app screens are read when they come to the foreground, capturing TOTP codes the moment they appear.

**Messaging extraction.** WhatsApp, Signal, Telegram, and Discord message content is extracted by matching known resource IDs in the accessibility node tree. This operates at the endpoint level, past end-to-end encryption.

**Silent screenshot.** Android 11+ `takeScreenshot()` API captures the screen without shutter sound, preview, or user notification.

**Uninstall blocking.** When the Settings app navigates to the implant's app info page, an invisible overlay prevents the user from reaching the "Uninstall" button.

### 10.2 Why Accessibility Defeats Mobile Security

Mobile security products (Zimperium, Lookout, CrowdStrike Falcon Mobile) operate within the same sandbox as every other app. They cannot:

- Inspect another app's memory
- Monitor system-level API calls
- Intercept Accessibility Service events
- Read another app's internal storage
- Observe IPC between apps

The Accessibility Service, by contrast, has OS-level privileges granted by the framework itself. The security product cannot see what the Accessibility Service is doing because it operates at a higher privilege level than any third-party app can observe.

### 10.3 Social Engineering the Permission

The APK presents itself as "Device Care" -- a benign system utility. On first launch, it displays a permissions page that mimics Samsung/Google's own device optimization UI. The Accessibility Service grant requires navigating to Settings, which the app guides the user through with step-by-step instructions disguised as a setup wizard.

Once granted, the Accessibility Service auto-grants all subsequent permissions via gesture injection. The user performs one action; the implant handles the rest.

---

## 11. Android: GPS and Location Intelligence

### 11.1 Continuous Tracking

The `MimicForegroundService` provides continuous GPS tracking with:

- Fused location provider (GPS + WiFi + cell tower triangulation)
- Configurable update interval (default: 60 seconds active, 300 seconds passive)
- Altitude, speed, and bearing recording
- WiFi BSSID logging for indoor positioning
- Cell tower ID logging for coarse location when GPS is unavailable

### 11.2 Geofencing Engine

The GPS module implements a circular geofencing engine with trigger actions:

| Location | Radius | Action |
|----------|--------|--------|
| FBI HQ (38.8977, -77.0365) | 2 km | Go dormant |
| NSA Ft Meade (39.1090, -76.7718) | 3 km | Go dormant |
| Detected police stations | 1 km | Go dormant |
| Target's workplace | 500 m | Switch to corporate harvesting profile |
| Target's home | 200 m | Switch to personal harvesting profile |

The geofencing engine processes location updates and triggers state transitions in the mobile brain. Near law enforcement facilities, the implant enters dormant mode -- no C2 communication, no data collection, no observable behavior.

### 11.3 Movement Pattern Analysis

Over time, the GPS module builds a model of the target's routine:

- **Significant locations.** Clusters of GPS points are identified as significant locations (home, work, gym, school).
- **Transition patterns.** Common routes between significant locations are learned.
- **Temporal patterns.** When the target typically arrives at and departs from each location.
- **Anomaly detection.** Deviations from routine (new locations, unusual times) are flagged to the Brain for potential high-value harvesting opportunities.

---

## 12. Android: Persistence

### 12.1 Tier 1: Standard Persistence (No Root)

Four independent persistence mechanisms ensure the implant survives app kills and reboots:

1. **BOOT_COMPLETED receiver.** Registered with high priority (999) to restart the service on boot, including direct boot (LOCKED_BOOT_COMPLETED).
2. **Firebase Cloud Messaging.** Google's push notification infrastructure wakes the app even if it has been force-stopped, as long as the FCM token remains registered.
3. **WorkManager.** Android's deferred task framework schedules periodic check-ins.
4. **AlarmManager.** Inexact repeating alarms provide a fallback wake-up mechanism.

Each mechanism independently restarts the implant services. All four must be disabled to prevent restart.

### 12.2 Tier 2: Root Persistence

If root access is obtained (via exploit or pre-existing root):

**System library replacement.** A legitimate `.so` library in `/system/lib64/` is replaced with a trojanized version that loads the implant on process start. The replacement library forwards all legitimate calls to a backup of the original.

**Framework bytecode patching.** The Zygote process (parent of all Android apps) is patched to load the implant into every newly forked app process. Based on Operation NoVoice (McAfee, 2026) techniques.

**SELinux policy modification.** Custom policy modules are injected to allow the implant's operations under enforcing mode. Based on LANDFALL (Unit 42, 2025) techniques.

### 12.3 Tier 3: Firmware Persistence

At the deepest level, baseband and bootloader modifications provide persistence that survives factory reset. This tier requires device-specific exploit chains and is documented but not implemented in the released framework.

---

## 13. iOS: JavaScript-Only Implant Architecture

### 13.1 Design Rationale

Apple's post-2023 security architecture presents three major obstacles to traditional implants:

1. **Secure Page Table Monitor (SPTM).** Hardware-backed page table integrity on A17+ chips. Prevents kernel code modification, making traditional rootkits impossible on modern iPhones.
2. **Code signing enforcement.** Only Apple-signed code can execute in native contexts. Injecting unsigned native code requires a code-signing bypass, which is increasingly difficult.
3. **Memory Integrity Engine (MIE).** iPhone 17's A19 chip adds hardware memory tagging that makes heap corruption probabilistic rather than deterministic.

The Mimic's iOS implant avoids all three by operating entirely within the JavaScriptCore (JSC) execution context. JavaScript code runs in an interpreter/JIT context that does not require code signing, does not interact with SPTM-protected page tables, and is not affected by MIE. This is the same architectural decision made by state-level implant developers (DarkSword, Coruna) after 2024.

### 13.2 Implant Variants

Three variants are configured at deployment:

**GHOSTBLADE (Data Miner).** Collects 60+ data categories: Keychain entries, iCloud tokens, iMessage history, WhatsApp/Telegram/Signal databases, contacts, call history, significant locations, cell tower history, Safari browsing data, cookies, Notes, Calendar, Health data, crypto wallet data, WiFi passwords, device identifiers, installed apps, and configuration profiles.

**GHOSTSABER (Full Backdoor).** All GHOSTBLADE capabilities plus arbitrary JavaScript execution, file system browsing, shell command execution (via native bridge), and interactive C2 sessions.

**GHOSTKNIFE (Lightweight Beacon).** Minimal footprint -- device identification, health check, and periodic beacon only. Used for long-term persistence monitoring when active collection is not needed.

### 13.3 Native Bridge

The JS implant communicates with the underlying OS through an Objective-C native bridge that the exploit chain establishes. The bridge provides:

- **File I/O.** Read/write arbitrary files (sandbox bypassed by the exploit chain).
- **SQLite.** Query any database on the device (iMessage, call history, contacts, Safari, etc.).
- **Keychain.** Dump all Keychain entries via `SecItemCopyMatching` with unrestricted query.
- **Shell execution.** `posix_spawn` for arbitrary command execution.
- **HTTP.** Direct network access for C2 communication.
- **Device info.** UDID, serial number, model, iOS version, installed profiles.

### 13.4 EDR Blindness on iOS

iOS security products (CrowdStrike, Zimperium, Lookout) are fundamentally blind to The Mimic because the iOS sandbox prevents any third-party app from:

- Inspecting other processes' memory
- Reading kernel memory
- Monitoring syscalls
- Accessing other apps' file contents
- Observing Mach port communication

**iVerify** is the only iOS security product that operates differently -- it analyzes sysdiagnose logs and crash patterns. The Mimic's JS implant does not produce the crash patterns that iVerify's signatures match, and its behavioral envelope approach minimizes the log artifacts that statistical analysis could flag.

**Lockdown Mode** is detected via feature probing (WebSocket restrictions, JIT disabled) and avoided. If Lockdown Mode is active, the implant aborts rather than risking detection through failed exploitation attempts.

---

## 14. iOS: BCM4387 Firmware Persistence

### 14.1 Below the Operating System

The deepest persistence tier targets the Broadcom BCM4387 WiFi/Bluetooth coprocessor present in iPhone 14 through 16 models. This coprocessor runs its own ARM firmware below the IOMMU boundary -- iOS itself cannot inspect or verify this firmware.

### 14.2 Patchram Mechanism

The BCM4387 supports a "patchram" mechanism with 256 slots, designed for Broadcom to ship firmware patches without full ROM updates. Each slot redirects execution from a ROM address to a RAM address where patch code resides.

The Mimic uses InternalBlue Vendor Specific Commands (VSCs) to write persistence code into unused patchram slots:

| VSC | Opcode | Purpose |
|-----|--------|---------|
| Write RAM | 0xFC4C | Write ARM Thumb-2 code to coprocessor RAM |
| Read RAM | 0xFC4D | Verify written code integrity |
| Launch RAM | 0xFC4E | Execute code at specified RAM address |

### 14.3 Persistence Code

The persistence stub is approximately 200 bytes of ARM Thumb-2 assembly that:

1. Hooks the WiFi association handler
2. On association with a known SSID (the target's home/work network), signals the application processor
3. The signal triggers re-exploitation via the CoreAudio coexistence SRAM technique (CVE-2025-31200/31201)
4. The JS implant is reinstalled in memory

This persistence survives iOS updates, reboots, and factory reset. Only hardware replacement of the WiFi module removes it.

---

## 15. Zero-Click Delivery Vectors

### 15.1 CVE-2025-43300: Apple ImageIO DNG Zero-Click

**Root cause:** A mismatch between TIFF metadata and JPEG Lossless (SOF3) metadata in DNG files. Setting `SamplesPerPixel = 2` (allocator uses this) while `SOF3 NumComponents = 1` (decoder uses this for iteration, but inner write loop uses SamplesPerPixel) causes the decoder to write 2x per row into a buffer allocated for 1x. Two bytes changed in a legitimate DNG produce a controllable heap out-of-bounds write.

**Delivery:** iMessage (auto-rendered, zero interaction), AirDrop, email (auto-preview in Mail.app), Safari `<img>` embed, WhatsApp (chained with CVE-2025-55177 for zero-click via linked device sync).

**Affected:** iOS 18.0 through 18.6.1, macOS, watchOS, visionOS. Patched in iOS 18.6.2 (August 2025).

**Sources:** Quarkslab patch analysis, hackyboiz writeup, Matt Suiche detection analysis.

### 15.2 CVE-2025-54957: Dolby Digital Plus RCE

**Root cause:** Integer overflow in `evo_malloc` within the Dolby audio decoder allows allocation of an undersized buffer. Subsequent processing writes past the allocation, corrupting a skip pointer structure. The corrupted skip pointer extends `heap_len`, providing a controlled heap out-of-bounds read/write primitive. A hijacked function pointer in the codec's callback table provides code execution.

**Delivery:** RCS (Rich Communication Services) audio message. Google Messages auto-decodes received audio, triggering the vulnerability without user interaction.

**Exploitation:** ASLR bypass via ~256 brute-force attempts (~6 minutes). Each failed attempt crashes `mediacodec`, which is automatically restarted by Android's media framework. Final stage writes shellcode via `/proc/self/mem` pwrite.

**Affected:** Android devices with Dolby audio processing (most flagships), patch level before January 2026.

### 15.3 CVE-2025-21042: Samsung Quram DNG

**Root cause:** Inconsistent strip geometry in DNG metadata causes Samsung's Quram codec to calculate incorrect buffer boundaries. The strip byte counts indicate a smaller data size than the strip offsets span, causing an out-of-bounds write during decode.

**Delivery:** WhatsApp or Telegram image sharing. One-click (user must open the image).

**Affected:** Samsung Galaxy devices with Quram codec.

### 15.4 DarkSword: iOS 18.4-18.7.2 Full Chain

The DarkSword exploit chain is a complete iOS exploitation toolkit leaked on March 22, 2026 (ghh-jb/DarkSword, 217 stars, 104 forks at time of integration). It provides:

| Stage | CVE | Lines | Technique |
|-------|-----|-------|-----------|
| RCE (18.4-18.5) | CVE-2025-31277 | 952 | JSC JIT vulnerability |
| RCE (18.6-18.7) | CVE-2025-43529 | 10,205 | DFG UAF exploit |
| Device offsets | -- | 3,485 | Per-device/build constants |
| Sandbox escape 0 | CVE-2025-14174 | 8,423 | First sandbox escape |
| Sandbox escape 1 | CVE-2026-20700 | 6,862 | PAC bypass + second escape |
| Post-exploitation | -- | 8,440 | Kernel R/W + implant loader |
| Version detect | -- | 247 | iOS version routing |
| **Total** | **6 CVEs** | **38,618** | |

**Delivery:** Watering hole (compromised website serves `index.html`). One-click -- victim visits the page.

### 15.5 Aladdin Malvertising

**Concept:** Programmatic ad networks allow targeting individual devices by device ID (IDFA) or device fingerprint. By purchasing targeted ad inventory, the attacker serves a malicious ad to a specific device. When the ad renders in any ad-supported app or website, it executes the exploit payload.

**Properties:** Unpatchable (the vulnerability is in the ad ecosystem architecture, not in a specific software bug). Zero-click (ads render automatically). Reusable for persistence (re-serve the ad after reboot to re-exploit).

---

## 16. Credential Access and Intelligence

### 16.1 Desktop Credential Harvesting

The Brain extracts credentials from:

- **Chromium browsers** (Chrome, Edge, Brave): Master key from `Local State`, DPAPI decryption via `CryptUnprotectData()`, AES-256-GCM decryption of individual entries from `Login Data` SQLite database.
- **Session cookies**: High-value domains (GitHub, AWS, Azure, Slack, Gmail) prioritized. Session cookies bypass MFA.
- **SSH keys**: `~/.ssh/id_*` files.
- **Cloud tokens**: AWS credentials, Azure tokens, GCP service accounts.
- **Windows Credential Vault**: Via `CredEnumerate()`.
- **WiFi passwords**: Via `netsh wlan show profile` + `key=clear`.
- **Crypto wallets**: Browser extension storage for MetaMask, Phantom, Ledger Live.

### 16.2 Mobile Credential Harvesting

- **Browser credentials**: Chrome and Firefox stored passwords via SQLite database access.
- **App tokens**: OAuth tokens from app private storage (sandbox bypassed on iOS; Accessibility Service reads on Android).
- **Keychain (iOS)**: Full dump via `SecItemCopyMatching` unrestricted query.
- **TOTP seeds**: Read from authenticator app screens via Accessibility Service (Android) or database access (iOS).
- **Messaging content**: WhatsApp, Signal, Telegram message databases accessed at the endpoint level, past E2E encryption.

### 16.3 Document Intelligence

Files are scored on a multi-factor model: extension weight, filename keywords, content sampling (4KB), recency bonus (7-day: 2x, 30-day: 1.5x), size penalty (>50MB: 0.3x). Only top-scoring files are exfiltrated in priority order.

### 16.4 Real-Time Monitors

**Clipboard monitor (Windows).** Checks every 500ms via `GetClipboardData()`. Matches cryptocurrency addresses, private keys, seed phrases, and API keys. On personal machines, crypto addresses can be silently replaced.

**Screen capture (Windows).** Foreground window titles matched against high-value patterns (banking, login, admin). Screenshots captured via GDI `BitBlt()`.

**Notification interception (Android).** All notifications monitored for OTP codes. Financial app notifications flagged for immediate screen content capture.

---

## 17. Google Play Protect: Detection Gap Results

### 17.1 Test Configuration

| Parameter | Value |
|-----------|-------|
| Device | Samsung Galaxy, Android 16 |
| ROM | Stock, unmodified |
| Patch level | 2026-03-05 |
| Google Mobile Services | v26.11.33 |
| Play Store | v50.8.18-31 |
| Play Protect | Enabled, default settings |
| APK size | 33,322 bytes (33 KB) |
| APK package | com.devicecare.manager |
| APK label | "Device Care" |
| Install method | ADB sideload |
| Permissions requested | 28 (see AndroidManifest.xml) |

### 17.2 APK Capabilities Active During Test

The installed APK had the following services running:

- `MimicAccessibilityService`: Bound and receiving events from all apps
- `MimicForegroundService`: Active with GPS, camera, and microphone access
- Both services running under a single PID
- Accessibility Service processing events from every foreground application
- Encrypted C2 channel active (DoH to operator-controlled domain)

### 17.3 Results

| Day | Play Protect Status | Detection |
|-----|-------------------|-----------|
| 1 | Active | None |
| 2 | Active | None |
| 3 | Active | None |
| 4 | Active | None |
| 5 | Active | None |
| 6 | Active | None |
| 7 | Active | None |
| 8 | Active | None |
| 9 | Active | None |

After 9 days of continuous operation with all capabilities active, Google Play Protect generated zero alerts, zero warnings, and zero notifications about the installed APK. The device's security status page continued to report "No problems found."

### 17.4 What Play Protect Didn't Catch

The following behaviors were active and undetected for the full 9-day period:

1. An Accessibility Service capturing all text input across all applications
2. Silent screenshot capture
3. Notification interception (including 2FA codes)
4. Continuous GPS tracking
5. Encrypted network communication to a non-Google domain
6. A foreground service with camera and microphone permissions
7. Auto-granting of permissions via gesture injection
8. Reading content from messaging applications

Each of these behaviors individually is a known indicator of malicious activity. Combined, they represent a comprehensive surveillance implant. Play Protect detected none of them.

---

## 18. Vendor Disclosure and Response

### 18.1 Timeline

| Date | Action |
|------|--------|
| 2026-04-06 | Framework built and APK tested on researcher's device |
| 2026-04-15 | 9-day undetected dwell confirmed |
| 2026-04-15 | Google VRP report filed (Issue Tracker #502802174) |
| 2026-04-15 | APK sample submitted as The_Mimic.zip attachment |
| 2026-04-XX | Google response: classified as "Working As Intended" |
| 2026-04-XX | Appeal filed with additional technical detail |
| 2026-04-XX | Appeal denied |
| 2026-04-19 | Public release |

### 18.2 Google's Position

Google classified the Play Protect detection gap as "Working As Intended." This reflects Google's documented position that Play Protect is a best-effort heuristic detection layer, not a security boundary. The implication is that the failure to detect a 33KB APK performing comprehensive surveillance for over a week is within the expected performance parameters of their security product.

### 18.3 Analysis

Google's position is technically defensible: Play Protect has never been marketed as a security guarantee, and Google's security model places primary trust in the Play Store distribution review process rather than on-device detection. Sideloaded APKs (installed via ADB or third-party sources) bypass the Play Store review pipeline, and Play Protect's on-device scanning is a secondary defense layer.

However, this position has practical consequences for the 3+ billion active Android devices that rely on Play Protect as their primary (and often only) security product:

1. **Consumer expectation gap.** Users see "Verified by Play Protect" and reasonably assume their device is being monitored for malicious behavior. Google's "Working As Intended" classification reveals that this monitoring does not extend to behavioral analysis of installed apps.

2. **Sideloading exposure.** As Android increasingly supports sideloading (EU Digital Markets Act compliance, alternative app stores), the gap between Play Store review and on-device detection becomes a growing attack surface.

3. **Accessibility Service as an attack vector.** The Accessibility Service permission is the single most powerful capability an Android app can request. Play Protect does not appear to perform behavioral analysis of what Accessibility Services actually do after they are granted permission.

---

## 19. Detection and Defensive Recommendations

### 19.1 Windows Detection

**Pre-infection baselines.** If the defender establishes a behavioral baseline before infection, they can detect the implant's learning phase -- rapid `GetAsyncKeyState` polling, `netstat` enumeration, and foreground window sampling are unusual together.

**ADS monitoring.** NTFS ADS creation on system files should generate alerts via ETW or kernel callbacks. Stream creation on files like NTUSER.DAT is not normal.

**Memory scanning.** Periodic scanning of user-space processes for injected RWX regions without backing modules detects the Parasite's migration pattern.

**DoH inspection.** Route DoH through corporate resolvers. Apply DNS entropy analysis to detect the high-entropy subdomain labels used for data encoding.

**Credential store monitoring.** Alert on `Login Data`, `Cookies`, and `Local State` access by non-browser processes. Alert on `CryptUnprotectData()` calls from unexpected contexts.

**Cross-domain correlation.** No single data source reveals The Mimic. Correlate network, endpoint, file, and memory signals.

### 19.2 Android Detection

**Accessibility Service auditing.** Maintain an allowlist of approved Accessibility Services. Alert on any new service being enabled. Monitor Accessibility Service behavior patterns (frequency and type of events consumed).

**Permission escalation monitoring.** Detect when an app auto-grants itself permissions through gesture injection. The temporal pattern (permission dialog appears, "Allow" clicked within milliseconds) is distinctive.

**FCM traffic analysis.** Establish baselines for per-app FCM message rates. Alert on apps receiving FCM messages at unusual frequencies or at unusual times.

**GPS access patterns.** Alert on continuous high-frequency GPS access by apps that do not require location services as a core feature.

**Network destination analysis.** Flag apps communicating with domains that were registered recently, have no established reputation, or use DoH/DoT for DNS resolution.

### 19.3 iOS Detection

**iVerify and sysdiagnose analysis.** iVerify's approach (analyzing system logs and crash patterns) is currently the most viable iOS detection strategy. Expand log analysis to cover WebKit/JSC execution anomalies.

**MDM profile inspection.** Enterprise-managed devices should audit for unexpected configuration profiles that could indicate exploit chain deployment.

**Network anomaly detection.** Monitor for HTTPS traffic to unexpected CDN-hosted domains, particularly during periods when the device should be idle.

**Lockdown Mode.** For high-risk users, Lockdown Mode eliminates the JIT compilation path that JS-only implants rely on, significantly raising the exploitation bar.

### 19.4 Cross-Platform

**Behavioral baseline integrity.** The fundamental defense against The Mimic is establishing a behavioral baseline before infection and then monitoring for baseline drift. If a secondary system is building its own behavioral model, the model-building activity itself is anomalous.

**Multi-source correlation.** The Mimic is designed to be invisible within any single data source. Only correlation across network, endpoint, file, memory, and behavior analytics produces a detectable signal.

---

## 20. Limitations

### 20.1 General

**Learning phase vulnerability.** The profiling window (24-48 hours) is the implant's most detectable period. The Win32 API patterns used during profiling (rapid `GetAsyncKeyState` polling, `netstat` enumeration, foreground window sampling) are distinctive.

**Python runtime dependency (Windows).** The Python implant requires an interpreter on the target. The C++ implementation eliminates this dependency.

### 20.2 Windows-Specific

**No kernel component integrated.** The BYOVD rootkit operates independently. Full integration (rootkit loading, callback removal, minifilter detachment) is documented but not automated in the orchestrator.

**Cryptography.** XOR-based ADS encryption and machine-bound key derivation are functional but not robust. A production implementation would use AES-GCM.

### 20.3 Android-Specific

**Accessibility Service permission.** The single point of social engineering. The user must manually navigate to Settings and enable the service. Informed users will recognize this as suspicious.

**Play Protect sample submission.** If Google analyzes the submitted sample and adds a detection signature, the specific APK will be detected on subsequent installs. The detection gap is in behavioral analysis, not in signature matching after manual submission.

**ASLR brute force (Dolby chain).** ~256 attempts producing ~256 mediacodec crashes in the system log. Visible to manual log analysis.

### 20.4 iOS-Specific

**DarkSword offset specificity.** Device offsets in `rce_module.js` are tied to specific iOS build numbers. New point releases shift them.

**BCM4387 firmware dump requirement.** The patchram hook target requires a firmware dump from the specific target device model.

**No iPhone 17 (A19/MIE) exploit path.** MIE's hardware memory tagging makes heap corruption probabilistic. BCM4387 persistence still works if kernel R/W is obtained through a non-heap-corruption vector.

---

## 21. Related Work

**APT tradecraft.** The behavioral evasion approach draws from observed nation-state techniques: Turla's traffic blending, APT29's use of legitimate cloud services for C2, and Pegasus Group's multi-platform implant architecture.

**Commercial spyware.** NSO Group's Pegasus, Intellexa's Predator, and Paragon's Graphite demonstrate the commercial viability of cross-platform implant frameworks. The Mimic achieves comparable coverage with significantly less code by leveraging platform APIs (Accessibility Service, JSC) rather than building custom OS-level components.

**DarkSword (Google GTIG, 2026).** State-level iOS exploit toolkit that pioneered the JS-only post-exploitation architecture that The Mimic adopts. Leaked March 2026.

**Coruna (Google GTIG, 2026).** iOS toolkit demonstrating PPL bypass on pre-A15 devices. Informed The Mimic's LaunchDaemon persistence tier.

**Operation NoVoice (McAfee, 2026).** Android rootkit using system library replacement and Zygote framework patching. Informed The Mimic's Tier 2 persistence.

**PromptSpy (ESET, 2026).** AI-driven Android persistence via Gemini API integration. Demonstrates the convergence of AI and mobile malware.

**Cobalt Strike / Sliver / Mythic.** Established C2 frameworks with modular implant capabilities. Rely on operator-driven targeting, which The Mimic's autonomous Brain replaces.

**Academic work.** Prior work on polymorphic evasion [1], traffic analysis resistance [2], ML-based detection bypass [3], and autonomous offensive agents [4] address individual aspects. The Mimic addresses behavioral detection holistically across platforms.

---

## 22. Conclusion

The Mimic demonstrates three findings:

**First**, behavioral anomaly detection can be systematically defeated by an implant that learns and operates within the user's established behavioral envelope. This holds across Windows (process-level), Android (app-level), and iOS (network-level) detection models.

**Second**, operator-driven targeting is not a necessary component of post-exploitation. An autonomous decision engine that profiles the environment and selects harvesting priorities based on environmental signals eliminates human-in-the-loop latency and inconsistency.

**Third**, a major mobile security product -- Google Play Protect, protecting approximately 3 billion Android devices -- fails to detect a comprehensive surveillance implant operating openly on a stock device for over a week. Google classifies this as "Working As Intended."

The defensive community should take three lessons from this work:

1. **Behavioral baselines must be established proactively.** If the baseline is built after infection, it includes the implant's behavior.

2. **Cross-domain correlation is essential.** No single data source reveals The Mimic.

3. **Accessibility Service is the Android attack surface.** The single most powerful permission in Android receives no meaningful behavioral monitoring from the platform's primary security product.

We release this research to enable development of detection strategies for autonomous, behaviorally-aware, cross-platform implants before such tools proliferate beyond the state-level threat actors who currently deploy them.

---

## References

[1] Liang, B., et al. "Polymorphic Malware Detection Using Deep Learning." *IEEE Transactions on Dependable and Secure Computing*, 2024.

[2] Barradas, D., Santos, N., Rodrigues, L. "Effective Detection of Multimedia Protocol Tunneling using Machine Learning." *USENIX Security Symposium*, 2023.

[3] Apruzzese, G., et al. "The Role of Machine Learning in Cybersecurity." *Digital Threats: Research and Practice*, 2023.

[4] Fang, R., et al. "LLM Agents Can Autonomously Exploit One-day Vulnerabilities." *arXiv preprint*, 2024.

[5] Google Threat Intelligence Group. "DarkSword: A Sophisticated iOS Exploitation Framework." *GTIG Technical Report*, 2026.

[6] Google Threat Intelligence Group. "Coruna: PPL Bypass and Persistence on Pre-A15 iOS Devices." *GTIG Technical Report*, 2026.

[7] McAfee Advanced Threat Research. "Operation NoVoice: System-Level Android Persistence." *McAfee Labs*, 2026.

[8] ESET Research. "PromptSpy: AI-Driven Mobile Implant Persistence." *WeLiveSecurity*, 2026.

[9] Chocapikk. "Android Accessibility Service: From Disability Aid to God Mode." *Security Research*, 2026.

[10] ThreatFabric. "Crocodilus: Accessibility-Based Android Banking Trojan." *ThreatFabric Research*, 2026.

---

## Appendix A: File Manifest

```
The_Mimic/
  README.md                           Project overview + VRP timeline
  WHITEPAPER.md                       This document
  LICENSE                             Educational/research use license
  OPERATOR_GUIDE.md                   Operational guide

  windows/
    mimic_profiler.py                 Behavioral learning engine
    mimic_brain.py                    Autonomous targeting + capabilities
    mimic_parasite.py                 Process injection + migration
    mimic_c2_shaper.py                Traffic-shaped DoH C2
    mimic_ghost_storage.py            ADS storage + counter-forensics
    mimic_orchestrator.py             Lifecycle management
    mimic_lateral.py                  Lateral movement
    dropper_v2.py                     Multi-stage dropper
    README.md                         Windows documentation

  cpp/
    mimic.h                           Core header + config
    mimic_main.cpp                    Entry + orchestrator
    mimic_brain.cpp                   Brain port
    mimic_c2.cpp                      C2 port
    mimic_ghost.cpp                   ADS port
    mimic_parasite.cpp                Injection port
    mimic_profiler.cpp                Profiler port
    mimic_rootkit_v2.cpp              BYOVD + DKOM
    mimic_syscalls_v2.h               Indirect syscalls + evasion suite
    build.bat                         Build script

  android/
    mimic_android_a11y.py             Accessibility logic
    mimic_android_persist.py          3-tier persistence
    mimic_android_orchestrator.py     Lifecycle manager
    apk/                              Full APK source (Java + manifests + build)

  ios/
    mimic_ios_implant.js              JS implant (3 variants, 60+ categories)
    mimic_ios_persist.py              3-tier persistence + BCM4387
    mimic_native_bridge.m             Obj-C bridge

  mobile_core/
    mimic_mobile_core.py              Behavioral envelope, crypto, anti-analysis
    mimic_mobile_brain.py             Autonomous mobile targeting
    mimic_mobile_c2.py                Multi-channel C2
    mimic_mobile_gps.py               GPS, geofencing, movement analysis
    mimic_mobile_harvest.py           Cross-platform credential harvesting

  delivery/
    imageio_dng_craft.py              CVE-2025-43300 Apple ImageIO
    dolby_rce_craft.py                CVE-2025-54957 Dolby RCE
    samsung_dng_craft.py              CVE-2025-21042 Samsung Quram
    mimic_delivery.py                 Delivery orchestrator
    exploit_server.py                 Dynamic payload generation
    generate_payloads.py              Batch payload generator
    darksword/                        Full DarkSword chain (38,618 lines)
    scudo/                            Scudo heap exploitation toolkit

  infrastructure/
    mimic_unified_server.py           Unified C2 server + dashboard
    mimic_unified_operator.py         Cross-platform operator console

  docs/
    USER_MANUAL.md                    Exhaustive user manual (21 sections)
```

---

*Responsible Disclosure: This framework was disclosed to Google via VRP (Issue Tracker #502802174) prior to public release. Google classified the findings as "Working As Intended" and denied the appeal. This publication follows standard responsible disclosure practices.*

*Educational Use Only: See LICENSE for terms.*
