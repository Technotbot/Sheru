# Play Store Release Checklist (*Sheru Bhai: Mumbai Origins*)

Items already done in the repo (`v0.9.0`–`v0.10.0`), plus the final release steps that need Hiri's accounts/keys and a Godot 4.8 build machine.

## Already Built in Code & Docs
- Consent screen (`ui/privacy_screen.gd`): Analytics and personalised ads stay `OFF` until explicit player opt-in.
- Analytics & AdService rules (`autoload/analytics.gd`, `autoload/ad_service.gd`): >= 6 min interstitial cap, disabled in missions/cutscenes, optional rewarded retries capped daily, remove-ads flag support.
- Onboarding & UI i18n (`ui/tutorial.gd`, `data/i18n/en.json`, `data/i18n/hi_roman.json`): Roman Hindi / English toggle + 7-card tutorial.
- Store copy & rating notes (`docs/store_listing.md`): 33 episodes, Teen / IARC 12+ profile (zero firearms, zero gambling mechanics, zero real brands).

## Remaining Owner & Build Steps Before Play Console Upload
1. **Privacy Policy HTTPS URL**
   - Host your live Privacy Policy page (explaining local saves, optional analytics, and AdMob device IDs).
   - Replace `PRIVACY_POLICY_URL` in `ui/privacy_screen.gd:6` with that live URL.
2. **Real AdMob App & Unit IDs (`docs/ADS.md`)**
   - Install the Android AdMob plugin (e.g., Poing Studios `godot-admob-plugin` v4) into `addons/` and Android export template.
   - Replace Google's public test IDs in `data/config.json` (`ads.*`) and AndroidManifest metadata with your real AdMob IDs.
3. **Production Upload Keystore (`docs/ANDROID_BUILD.md`)**
   - Generate Hiri's upload keystore locally and supply `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER`, and `_PASSWORD` via env vars at export time (never commit the `.keystore` file).
4. **Reel Character Licence Decision (`data/config.json`)**
   - Either confirm written permission from the reel creators for the `"reel"` cast (`data/cast.json`), **or** flip `"active_cast_set": "original"` in `data/config.json` to ship the original `"Veer"` cast before Play Store launch.
5. **Final Cloud QA & Universal Export (Godot 4.8)**
   - Run `bash tools/qa_all.sh` (verified through `M32`) and review cutscene renders (`CINE_QA_DIR`).
   - Run `python3 art_src/voice_gen.py` to generate `.ogg` voices for the 68 new Chapter 4 lines in `data/voice_lines_hi.json`.
   - Export signed **Android AAB** (`"Android App Bundle"`, Play Store upload) and universal **APK** (`armeabi-v7a` + `arm64-v8a`) into local `builds/`.
6. **Play Console Metadata**
   - Paste copy from `docs/store_listing.md`, complete the **Ads** + **Data Safety** declarations, capture the 8 landscape screenshots (`16:9`), and submit the **IARC 12+** content-rating questionnaire.
