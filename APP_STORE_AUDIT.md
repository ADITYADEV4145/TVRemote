# TVRemote — App Store Readiness, Preflight & ASO Audit

Audited against:
- `safaiyeh/app-store-review-skill` (v1.5.0, Apple Guidelines through Oct 16, 2026)
- `truongduy2611/app-store-preflight-skills` (v1.1, synced 2026-10-16)
- `appeeky/aso-skills` (iOS App Store metadata & keyword rules)
- `asc` CLI v7.18.1 + 25 installed `asc` skills

---

## 1. Issues Found & Fixed in This Pass

| Area | Guideline / Rule | Finding | Resolution |
|---|---|---|---|
| **UI / Navigation** | 4.0 Design | On iOS 26+, `TabView` rendered a native `UITabBar` behind `FloatingTabBar`, producing two stacked tab bars. | Replaced `TabView` on iOS 26+ with `TabDeck` (`UIViewControllerRepresentable` hosting persistent `UIHostingController`s without `UITabBarController`) in `TVRemote/Screens/RootScreen.swift`. Added regression UI test `testSingleTabBarRenderedWithoutDuplicateNativeBar`. |
| **App Icon** | 2.3 / Preflight | No `Assets.xcassets` or 1024×1024 `AppIcon` existed in the project. | Added `TVRemote/Assets.xcassets/AppIcon.appiconset/AppIcon.png` (1024×1024 opaque RGB PNG, `hasAlpha: no`) and configured `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`. |
| **Privacy Manifest** | 5.1.1 / Required Reason API | App uses `UserDefaults` (`@AppStorage` + `LiveTVSession`) with no `PrivacyInfo.xcprivacy`. | Added `TVRemote/PrivacyInfo.xcprivacy` declaring `NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`, and `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1`). Validated with `plutil -lint` inside built Release `.app`. |
| **Release Version & Encryption** | 2.1 / Export Compliance | `MARKETING_VERSION` was `0.1.0`; `ITSAppUsesNonExemptEncryption` was missing. | Updated `project.yml` to `MARKETING_VERSION: "1.0.0"`, `CURRENT_PROJECT_VERSION: "1"`, and `ITSAppUsesNonExemptEncryption: false`. |
| **App Completeness (Voice)** | 2.1 App Completeness | `VoiceScreen` showed `"Voice isn't connected yet"` while `Packages/TVVoice` already existed unlinked. | Fixed macOS case-insensitive APFS target collision (`TVVoiceCLI`) and iOS 26 SDK `Speech.SpeechTranscriber` ambiguity in `Packages/TVVoice`; linked `TVVoice` + `TVVoiceApple`; added `VoiceCommandBridge`; wired live on-device speech capture, typed natural-language commands, and interactive clarification choices in `VoiceScreen`. |
| **App Completeness (Scenes)** | 2.1 App Completeness | `ScenesScreen` / `SceneReviewScreen` had disabled `"Run unavailable"` button and `"not connected in this build"` copy. | Added `SceneRunner` and live step-by-step execution on the active TV (with per-step acknowledgment, stop-on-first-failure, and no automatic replay). |
| **App Completeness (Dead Stubs)** | 2.1 / 2.2 / 3.1.1 | Production `SettingsScreen` exposed non-functional `"TV Remote Plus"` (fake prices, disabled Purchase, `"Policy not published yet"`) and `"Siri & Shortcuts"` (`"Not installed in this build"`), plus `"Hardware not validated"` dev copy in Compatibility. | Removed unfinished stubs from production `SettingsScreen`, gated debug-only preview screens behind `#if DEBUG`, and updated Compatibility, Privacy, Voice Settings, and Support Report copy for Release. |
| **Permission Pre-Alert** | 5.1.1(iv) | `.network` pre-permission screen instructed `"Allow Local Network access..."` and offered a `"Not now"` skip button. | Updated copy to explain purpose neutrally and kept a single `"Find TVs"` action leading to discovery. Added clear `NSLocalNetworkUsageDescription`, `NSMicrophoneUsageDescription`, and `NSSpeechRecognitionUsageDescription` in `Info.plist`. |

---

## 2. Verification & Test Results

| Suite | Result | Details |
|---|---|---|
| `Packages/TVRemoteKit` (`swift test`) | **47 / 47 passed** | Roku, Google TV, Samsung Tizen, LG webOS drivers, discovery, Wake-on-LAN, Keychain, connection recovery |
| `Packages/TVVoice` (`swift test`) | **23 / 23 passed** | Grammar, content search, app catalog, controller, pipeline, golden set |
| `tvvoice eval` | **PASS (99.3% core)** | Core 552/556 (99.3%, 95% gate pass), Negative 4/4 (100%), Search 52/53 (98.1%), p95 0.79 ms |
| `TVRemoteTests` (`xcodebuild test`) | **34 / 34 passed** | 28 `ConnectionManagerTests` + 6 new `VoiceAndScenesTests` |
| `TVRemoteUITests/RemoteKeyTests` (`xcodebuild test`) | **13 / 13 passed** | All 10 existing UI tests + single tab bar, clean Settings, and live Voice command execution |
| Release Build (`iPhoneSimulator26.5` SDK) | **BUILD SUCCEEDED** | Verified `Assets.car` (`AppIcon`), `PrivacyInfo.xcprivacy` (`plutil -lint: OK`), `Info.plist` keys, zero `#if DEBUG` leaks |
| SDK Requirement | **PASS** | Built with Xcode 26.6 (`17F113`) / iOS 26.5 SDK (satisfies Apple's April 28, 2026 iOS 26 SDK requirement) |

---

## 3. Canonical ASO Metadata (`./metadata/en-US/`)

- **Title (30/30):** `TV Remote: Wi-Fi Smart Control`
- **Subtitle (30/30):** `Roku, Google, Samsung & LG TVs`
- **Keywords (98/100):** `television,controller,tizen,webos,android,voice,touchpad,keyboard,channel,volume,hdmi,streaming,home`
  - Zero repeated words across Title / Subtitle / Keywords; singular forms; no `"app"` or category name.
- **Promotional Text (166/170):** Ready in `metadata/en-US/promotional_text.txt`
- **Description, What's New & App Review Notes:** Ready in `metadata/en-US/`

---

## 4. Final Steps Before You Hit "Submit for Review" in App Store Connect

These items require your Apple Developer account credentials / hosting and cannot be completed offline without auth:

1. **Signing & Team ID:** Open `TVRemote.xcodeproj` (or set `DEVELOPMENT_TEAM` in `project.yml`) and select your Apple Developer Team for automatic signing with bundle ID `com.adityapunjani.TVRemote`.
2. **Host Privacy Policy & Support URLs:** Publish a simple HTTPS Privacy Policy page (matching `PrivacyScreen`: no account, no tracking, local Wi-Fi + on-device speech only) and Support URL, then enter both in App Store Connect.
3. **Authenticate `asc` & Create App Record:**
   ```bash
   asc auth login
   # Create app record in App Store Connect for com.adityapunjani.TVRemote if not yet created
   ```
4. **Capture Required App Store Screenshots:** Capture 6.9" iPhone (1320×2868 or 1290×2796) screenshots from Simulator (Remote, Apps, Voice, Scenes, My TVs) and upload via `asc screenshots upload` or App Store Connect.
5. **Archive & Upload Real-Device Build:**
   ```bash
   xcodebuild -project TVRemote.xcodeproj -scheme TVRemote -configuration Release \
     -destination 'generic/platform=iOS' -archivePath build/TVRemote.xcarchive archive
   ```
   Then upload via Xcode Organizer or `asc builds upload`, sync metadata from `./metadata/en-US/`, complete the App Privacy nutrition label ("Data Not Collected") and Age Rating (4+), and submit for review.
6. **Recommended Pre-Submission Check:** Test pairing and key commands against at least one physical Roku, Google TV, Samsung, or LG TV on your home Wi-Fi (all automated tests run against simulated drivers).
