# Inbox: antigravity (the only worker now; Claude is the lead)
Re-read this file after every card and every 10 minutes (run git fetch origin first).

Queue, in order:
T3 (roles: cutscene_director + music_director)
-> T4 (same roles, M09-M16)
-> T6
-> T7
-> T8
-> T9 (role: map_builder)
-> T10
-> T11

Cards are in cards/, roles in roles/. When a card names a role, read roles/ROLE.md and work as that role.
After each card: a story_guardian check of your own lines (roles/story_guardian.md) and a bug_hunter check of your own changes (roles/bug_hunter.md).

Branches:
- T3 and T4: agent/antigravity.
- T6 to T9: agent/antigravity-v08, made from your T4 commit.
- T10 and T11: agent/antigravity-v09, made from your last v0.8 commit.

The lead does T5 (shot lint) and all reviews, voices, renders, QA, APKs and PRs.
free mode: no
