# T10 (Codex): v0.9 Play Store launch prep, part 1 (after T8)

## Files you own
autoload/ad_service.gd, autoload/analytics.gd, a new ui/privacy_screen.gd, the settings privacy section, and tests/ads_check.*.

## Build
- **Rewarded and interstitial ad hooks** through the existing AdService. Keep a stub provider plus an interface for a real SDK; do not add a real SDK.
  - Rewarded: retry a mission from its checkpoint for free, double the job pay.
  - Interstitials: never during missions or cutscenes; at most one every 6 minutes.
- **Analytics events:** mission start, complete and fail, ad watched, store purchase, session length. Stub backend; keep it off until the player agrees.
- **First-launch privacy and consent screen:** ads personalisation and analytics opt-in, saved in settings, with a link placeholder for a privacy-policy URL.
- **Headless test:** interstitial timing rules and consent gating.
