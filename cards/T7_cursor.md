# T7 (Cursor): v0.8 social media + crime news apps

## Files you own
New: ui/phone/apps/gram_app.gd, ui/phone/apps/news_app.gd, data/social.json, data/news.json, and your entries in data/phone_apps.json.
Follow the phone contract in LEAD_UPDATE.md.

## Build
- **"GullyGram" (fictional) social app**
  - Sheru's profile and follower count: GameState flags followers_*, and hud.set_followers.
  - A feed of posts made from story moments: data/social.json, keyed by mission id, each with caption, likes, and 3-6 comments from NPCs, fans, rival gangs and haters, in natural Roman Hindi/Hinglish.
  - Trend tags react to what the player did: gang war won, mall visit, wanted level.
- **Reels:** a "Post reel" button after a fight or stunt (call `GullyGram.post_reel(kind)` from your own static helper). Views and followers climb over time. Viral reels (over 1 lakh) unlock a side-job text. Keep it data-driven.
- **"Mumbai Khabar" (fictional) crime news app:** headlines from data/news.json, keyed by mission id, plus generated headlines for the wanted level and gang wars (read GameState).
- Writing: comments must sound like real Indian social media, be funny, and push the story's mysteries (₹47, taxi 47, the black car). No real brands, no slurs.

## Done when
- REPORT.md lists the files and the hooks the lead must wire (for example where post_reel gets called).
