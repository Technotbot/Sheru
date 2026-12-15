# T8 (Codex): v0.8 UPI-style pay + bank + side-job apps

## Files you own
- New: ui/phone/apps/pay_app.gd, ui/phone/apps/rides_app.gd, autoload/pay.gd (register it in project.godot), tests/pay_check.gd and tests/pay_check.tscn, and your entries in data/phone_apps.json.
- Small hooks: world/stores.gd (pay choice at the counter), autoload/economy.gd (transaction log).
- Follow the phone contract in LEAD_UPDATE.md.

## Build
- **"PaisaPay" (fictional) bank and pay app:** balance, transaction history (Economy changes with reason and time), and a QR scanner screen.
- **In shops:** the counter offers "Cash ya Scan?". Scan opens a QR screen and confirms with a success sound (Audio.play with an existing click/chime sound). The shopkeeper's existing line still plays.
- **"Sawari" (fictional) side-jobs app:** taxi, tiffin and parcel jobs, wired to the existing jobs autoload (autoload/jobs.gd). Shows active and available jobs and earnings.
- **Headless test pay_check:** buy with cash, buy with scan, history entries, insufficient funds. Prints "PAY ok" or "PAY FAIL ...".
- In-game money only, no real payment code, no real bank or UPI names.

## Done when
- REPORT.md lists the files and the test command:
  `godot --headless --path . res://tests/pay_check.tscn`
