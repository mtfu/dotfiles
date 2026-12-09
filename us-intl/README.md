# US International - herdr

US layout where AltGr only types æ ø å (AltGr+z/l/w, add Shift for Æ Ø Å).
Every other ctrl+alt combination is free for app shortcuts, e.g. herdr-app.

## Install on a new PC

1. Double-click `installer\setup.exe` (asks for admin).
2. Settings → Time & language → Language & region → English (US) → Keyboards:
   keep "US International - herdr", remove the others.
3. Sign out and in once.

## Rebuild

Open `usintlhd.klc` in Microsoft Keyboard Layout Creator 1.4,
Project → Build DLL and Setup Package, and copy the output over `installer\`.
