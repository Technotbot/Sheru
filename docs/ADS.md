# Ads

`autoload/ad_service.gd` is the only place that talks to an ad SDK.

- **Desktop / editor**: the *debug* provider shows a 2-second fake ad, so flows can be tested.
- **Android**: install a Godot 4 AdMob plugin (for example *Poing Studios godot-admob-plugin*, Android v4 for Godot 4.x) into `addons/` and the Android build template, and enable it in the export preset. `AdService` detects the `PoingGodotAdMob` or `AdMob` singleton automatically. If no plugin is found, ads are off and the game still runs.

## IDs

`data/config.json → ads` holds Google's public **test** ids. Replace `admob_app_id_android`, `admob_interstitial_android` and `admob_rewarded_android` with your own ids from the AdMob console before release. Also put the app id in the plugin's AndroidManifest meta-data. Never click your own live ads.

## Rules (enforced in code)

- No interstitial in the first 10 minutes, during a mission or a cutscene, or within 5 minutes of the last one. The only placement is after the TADBAN mission-passed screen.
- Rewarded ads are always optional: double a job's pay. Capped at 12 per day.
- A "remove ads" purchase sets `AdService.set_remove_ads(true)` (stored in `user://remove_ads.flag`). Hook your Play Billing plugin to it.
- No in-game cash for real money (plan decision). Cosmetics are the paid items.

## Before launch

Fill in the Play Console *Ads* declaration and the Data safety form (AdMob collects device ids), add a privacy policy URL, and set the content rating (teen: cartoon violence, no firearms in Part I).
