# Lead update 1 (from the cloud lead, Dec 15 2026)

For the Mac session that runs the agents/ setup. Apply this exactly, then report to Hiri.

Why: T1 (Chapter 2 M09-M16), T2 (road dividers and roadside fill) and T5 (start banner key art) are ALREADY DONE in v0.7.
All v0.7 work is now on GitHub as branch claude/v0.7-wip (commit 9a58ba7). Agents must work on top of it, or they redo finished work and clash with it.

## Do now
1. In work-antigravity, work-cursor and work-codex, run `git fetch origin`.
   - If a copy has any uncommitted or committed changes, save them first on a branch named `backup/OLD-BRANCH-NAME`.
   - Then run `git checkout -B agent/X origin/claude/v0.7-wip` (X = antigravity, cursor or codex).
2. In agents/BOARD.md, mark the old T1, T2 and the banner task CANCELLED (already done in v0.7).
   Add T3, T4 and T5 from cards/ in this branch as READY.
3. Replace agents/antigravity/INBOX.md with cards/T3_antigravity.md.
   Replace agents/cursor/INBOX.md with cards/T4_cursor.md.
   Replace agents/codex/INBOX.md with cards/T5_codex.md.
4. Append RULES.md from this branch to agents/README.md, keeping your existing rules.
5. Tell Hiri the three paste lines (one per agent, same style as before) and whether anything had to be backed up.

## From now on
- When Hiri says "review": in each work copy, push `agent/X` to origin as `agent/X`, then tell Hiri the commit ids.
- When Hiri says "lead update": fetch `origin/claude/team-board`, open the newest LEAD_UPDATE.md, and apply it.
