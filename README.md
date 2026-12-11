# Vibe Coding Workshop — Setup Scripts

[![Setup scripts tested on Windows and Mac](https://github.com/bigai-dev/vc-installation-script/actions/workflows/test-setup-scripts.yml/badge.svg)](https://github.com/bigai-dev/vc-installation-script/actions/workflows/test-setup-scripts.yml)

For workshop **assistants.** One script installs everything a student needs:
**Python 3.14 · Node.js · Git · GitHub CLI · Supabase CLI · Vercel CLI · Claude Code.**

Student prep guide → [VIBE_CODING_WORKSHOP_GUIDE.md](VIBE_CODING_WORKSHOP_GUIDE.md)

---

## How students run it now: Claude does it

Students paste one message into Claude (it is in the prep handbook). Claude reads
[CLAUDE_SETUP_GUIDE.md](CLAUDE_SETUP_GUIDE.md), downloads the same script as below,
opens it in its own window, and helps the student through the permission pop-up and
three sign-ins. At the end Claude shows the student this list:

```
==============================
 VCA SETUP RESULT
==============================
 Laptop: Windows
 1. Python       ✅
 2. Node.js      ✅
 3. Git          ✅ name and email set
 4. GitHub       ✅ signed in
 5. Supabase     ✅ signed in
 6. Vercel       ✅ signed in
 7. Claude Code  ✅
==============================
```

Every line ✅ → the student is ready and sends you nothing. Any line ❌ → the student
sends you a picture of the list on WhatsApp, and that student needs you. (So a student
you never hear from is either ready or has not started — the list can't tell you which.)

The same list, plus versions, paths and notes,
is saved on their laptop in the `vca-setup` folder inside their `VCA` folder
(`vca-setup-result.txt`, `vca-setup-details.txt`).

The way below is your backup, for when Claude can't do it.

## Run it by hand

**macOS** — open Terminal (Cmd+Space → type `Terminal` → Enter), paste this one line, press Enter:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/bigai-dev/vc-installation-script/main/script/fix-vibecode-mac.sh)"
```

**Windows** — on GitHub, green **Code** button → **Download ZIP** → **Extract All**. Open the `script` folder and **double-click `run-fixer.bat`**. When Windows asks for permission, click **Yes** — a second window opens and closes by itself.

> **Do not use "Run as administrator" any more** (Dec 2026). On laptops where that asks for another account's password or a PIN, everything was set up for the *wrong* Windows account and the student's own windows couldn't find the tools. The script now runs as the student and asks for permission by itself.

Takes 10–30 min. Near the end the window walks the student through three sign-ins (GitHub, Supabase, Vercel — each opens the browser), then prints the **VCA SETUP RESULT** list.

---

<details>
<summary><b>Done = every line ✅</b> — what the table means + redoing a sign-in</summary>

<br>

| Row says | Means |
|---|---|
| `Installed` / `AlreadyInstalled` / `PathFixed` | good |
| `Skipped` | diagnose mode or skipped Claude Code |
| `Failed` | read the `note:` line under the row, and any `Fix:` lines printed just above the table |

The script signs the student in by itself and takes git's name and email from their GitHub account. If a sign-in line says `not signed in`, **run the script again** — it skips what is done and only repeats the missing sign-in. Or do that one by hand:

```
gh auth login          # GitHub.com → HTTPS → web browser, paste the code
supabase login         # browser → GitHub → type the code back into the window
vercel login           # browser → GitHub
```

Smoke test — every line must print a version (paste in the same window):

```
python --version
node --version
npm --version
git --version
gh --version
supabase --version
vercel --version
claude --version
```

macOS: use `python3 --version` for the first line.

</details>

<details>
<summary><b>On the day</b> — Wi-Fi, timing, and what's normal</summary>

<br>

- **Use a phone hotspot,** not venue Wi-Fi. 30 laptops downloading at once kills venue Wi-Fi. Switch back once the table is green.
- **Silent for >10 min = stuck** → Ctrl+C, re-run. Under 3 min = it's just downloading, wait.
- **Mac, first run:** an Xcode installer may pop up (5–15 min) and Homebrew asks for the Mac password once — both normal. The cursor won't move while typing the password.
- **Intel Macs, or Macs on macOS 13–14:** the script skips Homebrew (it no longer has ready-made packages for them) and downloads each tool directly from its official site — it says so near the top. It asks for the Mac password once, to install Python. Normal; takes about 5–10 min.
- **Macs older than macOS 13.5:** the script stops at the start with a plain message. A free Software Update fixes it if one is offered; if not, that laptop is too old for the workshop tools.
- Scripts are **safe to re-run** anytime.

</details>

<details>
<summary><b>When it breaks</b> — quick fixes + where the logs are</summary>

<br>

| Symptom | Fix |
|---|---|
| "command not found" in smoke test | Close the window, open a fresh one. |
| Red row with a `Fix:` line printed above the table | Do what the `Fix:` line says, then re-run. |
| Red `node`: "Still v20…" (or another old version) | An older Node is in the way. Windows: Settings → Apps → uninstall **Node.js**, then re-run. Mac: ask the lead assistant. |
| Mac: asks for **Xcode** / "command line developer tools" | Nobody needs the full Xcode app. The script installs Apple's small command line tools by itself (Nov 2026) — type the Mac password when asked and wait 5–15 min. Only if Apple's window still pops up: click **Install** (never **Get Xcode**), then press Return in Terminal. |
| Mac: red `git` — "doesn't run" | Apple's command line tools broke (common after a macOS update). Re-run the script — it repairs them by itself now. |
| Mac: Supabase stops with an **Xcode** / "Command Line Tools" error | Fixed in the script (Nov 2026) — Supabase doesn't need Xcode; Homebrew's Supabase recipe checked for it. The script now downloads Supabase straight from Supabase. Re-run the script. |
| Red `claude` / `supabase` / `vercel` | Fresh window, re-run. |
| Windows: red `supabase` / `vercel` — "Doesn't run after installing" | The script already retried by itself (and for Supabase also tried Supabase's own download, the file `scoop install supabase` uses — no need to run that by hand). Usually the big download (~150 MB each) dropped on busy Wi-Fi, or antivirus removed it: re-run on a steadier connection. If Avast/AVG shows a quarantined `supabase.exe` or `vercel.exe`, restore it first. The log shows what the tool printed. |
| Mac: "This Mac runs macOS … need macOS 13.5 or newer" | System Settings → General → Software Update, install what's offered, re-run. If nothing newer is offered, the laptop is too old — borrow one. |
| Mac: blocked / "unidentified developer" | Use the one-line method above — it never gets blocked. |
| Mac: "no formula python@3.14" | `brew update`, then re-run. |
| Windows: no permission pop-up, or it asks for a password they don't know | Their account isn't an admin. The script carries on and reports what it could not install — that part needs whoever owns the laptop (or IT). |
| Windows: "This window is running as a different Windows account" | It was started with **Run as administrator**. Close it and double-click `run-fixer.bat` the normal way. |
| Windows: tools work in the script's window but **not in Claude or a new window** | The old "Run as administrator" problem (see above). Re-run the normal way — double-click. |
| Windows: "running scripts is disabled on this system" for `npm` / `vercel` | The script fixes this for the student's account. If the laptop's organisation locks that setting, the tools still work inside Claude; in PowerShell type `npm.cmd` / `vercel.cmd` instead. Supabase is not affected (it is a real program file now). |
| Windows: Avast/AVG flags a threat and removes **Version.dll** (Windows breaks) | Fixed in the script (Nov 2026) — Avast mistook the Supabase login for password theft. On a PC already hit: Avast → Menu → **Quarantine** → restore Version.dll (or use System Restore), then re-run the script **before** `supabase login`. |
| Windows: Supabase says you're not logged in | Run `supabase login` once more — the login is now kept in a file (`%USERPROFILE%\.supabase\access-token`) instead of the Windows password store. |
| Anything else | Close everything, open a fresh window, re-run. |

**Logs:** Windows `%TEMP%\fix-vibecode-*.log` · macOS `/tmp/fix-vibecode-*.log`
**PATH backups:** Windows `%USERPROFILE%\path-backups\` · macOS `~/dotfile-backups/`

</details>

<details>
<summary><b>"command not found" even after it installed</b> — what PATH does + manual fix</summary>

<br>

**Plain version:** PATH is the list of folders the computer searches when you type a command. A tool can install perfectly but not be on that list yet — so the terminal says "command not found." The script fixes this for you, but the change only kicks in in a **brand-new** window.

**The fix 9 times out of 10:** close the terminal completely, open a fresh one, run the smoke test again.

**What the script does automatically:**

- Finds where each tool actually landed and adds that folder to your PATH.
- On Windows it edits PATH the safe way — never `setx`, which silently corrupts a long PATH.
- Skips folders that don't exist and removes duplicate entries.
- Backs up your PATH first, so it's always reversible (locations above).

**Still missing after a fresh window?** Two hands-off options:

**Easiest — re-run the script.** It finds every tool, fixes PATH, and backs it up first. Nothing to type.

**Or paste this one block** — it finds all the tool folders for you, adds the missing ones to PATH (yours only, no duplicates), and tells you what it added. Then close the window and open a fresh one.

_Windows — PowerShell (this is one single line — paste it and press Enter):_
```powershell
$add=@(); $py=(Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python31*","C:\Python31*","C:\Program Files\Python31*" -Directory -EA 0 | Sort-Object Name | Select-Object -Last 1).FullName; if ($py) { $add += $py, "$py\Scripts" }; $add += "C:\Program Files\nodejs","C:\Program Files\Git\cmd","C:\Program Files\GitHub CLI","$env:APPDATA\npm","$env:LOCALAPPDATA\Microsoft\WinGet\Links","$env:USERPROFILE\.local\bin"; $u=[Environment]::GetEnvironmentVariable("Path","User"); foreach ($f in $add) { if ((Test-Path $f) -and (($u -split ';') -notcontains $f)) { $u="$u;$f"; Write-Host "Added: $f" } }; [Environment]::SetEnvironmentVariable("Path",$u,"User"); Write-Host "Done - close this window and open a fresh one."
```

_macOS — Terminal:_
```bash
for d in /usr/local/bin /opt/homebrew/bin /Library/Frameworks/Python.framework/Versions/3.14/bin /opt/homebrew/opt/python@3.14/libexec/bin "$HOME/.npm-global/bin" "$HOME/.local/bin"; do
  [ -d "$d" ] && ! grep -qF "export PATH=\"$d:\$PATH\"" ~/.zshrc && echo "export PATH=\"$d:\$PATH\"" >> ~/.zshrc && echo "Added: $d"
done
source ~/.zshrc
echo "Done - close this window and open a fresh one."
```

</details>

<details>
<summary><b>Options &amp; fallbacks</b> — diagnose mode, manual run</summary>

<br>

**Check only, no install:** macOS — add `-- --diagnose-only` to the end of the one-liner. Windows — `-DiagnoseOnly`. (Skip Claude Code: `--skip-claude-code` / `-SkipClaudeCode`.)

**Mac, never use Homebrew:** add `-- --no-homebrew` to the end of the one-liner — every missing tool is downloaded directly from its official site instead. This already happens automatically on Intel Macs and macOS 13–14.

**Mac, prefer double-click:** double-click `script/run-fixer.command`. First time macOS blocks it → **System Settings → Privacy & Security →** scroll down → **Open Anyway** (Monterey: **System Preferences → Security & Privacy → General**). Once per Mac.

**Windows manual run:** PowerShell as admin →
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\path\to\script\fix-vibecode.ps1"
```

</details>

<details>
<summary><b>Script won't run / antivirus deleted it</b> — install everything by hand</summary>

<br>

Two ways to put the 7 tools on a machine without the script. **Try the paste method first** — there's no file on disk for antivirus to quarantine.

**Method 1 — paste the commands** (dodges antivirus)

_Windows — PowerShell as administrator. Run block 1, then **close the window and open a fresh one**, then run block 2:_
```powershell
winget install -e --id Python.Python.3.14
winget install -e --id OpenJS.NodeJS.LTS
winget install -e --id Git.Git
winget install -e --id GitHub.cli
winget install -e --id Anthropic.ClaudeCode
```
```powershell
npm i -g supabase vercel
```
> If a winget line says no package was found, run `winget source update`, then run that line again.

_macOS — Terminal. Block 1 installs Homebrew + the base tools, block 2 finishes. Then close Terminal and open a new one:_
```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
[ -x /opt/homebrew/bin/brew ] && echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile && eval "$(/opt/homebrew/bin/brew shellenv)"
brew install python@3.14 node git gh
```
```bash
mkdir -p ~/.local/bin && curl -fsSL "https://github.com/supabase/cli/releases/latest/download/supabase_darwin_$([ "$(uname -m)" = arm64 ] && echo arm64 || echo amd64).tar.gz" | tar -xz -C ~/.local/bin supabase
npm i -g vercel
curl -fsSL https://claude.ai/install.sh | bash
echo 'export PATH="$HOME/.local/bin:/opt/homebrew/opt/python@3.14/libexec/bin:$PATH"' >> ~/.zshrc
```
> The first line puts Supabase in `~/.local/bin` straight from Supabase — not `brew install supabase/tap/supabase`, which stops with an Xcode error on Macs whose developer tools are out of date. The last line makes `claude`, `supabase` and `python3` (3.14, not Apple's old 3.9) work in new windows.

If antivirus also blocks the `npm i -g` line, tell it to **Allow** once (or pause protection for 10 min), then re-run that line.

**Method 2 — download the installers yourself** (install Node before the npm tools)

| Tool | Where |
|---|---|
| Python 3.14 or newer | <https://www.python.org/downloads/> (Windows: tick "Add to PATH") |
| Node.js LTS | <https://nodejs.org/en/download> |
| Git | <https://git-scm.com/downloads> |
| GitHub CLI | <https://cli.github.com/> |
| Supabase | macOS: `supabase_darwin_arm64.tar.gz` (Apple chip) or `supabase_darwin_amd64.tar.gz` (Intel) from <https://github.com/supabase/cli/releases/latest>, unzip `supabase` into `~/.local/bin` · Windows `npm i -g supabase` |
| Vercel | `npm i -g vercel` |
| Claude Code | macOS `curl -fsSL https://claude.ai/install.sh \| bash` · Windows `winget install Anthropic.ClaudeCode` |

Sign in with the commands under **Done = all green** above.

</details>

<details>
<summary><b>Before each cohort</b> — automatic cloud test + clean-VM test</summary>

<br>

**Automatic (no Windows device needed):** every change to the scripts is run for real on GitHub's free cloud computers — Windows Server 2025, Windows Server 2022 (built on the Windows 10 core; GitHub has no Windows 10 machines), Windows 11 (ARM), Apple-chip Macs on macOS 15 and 26 (the Homebrew route), plus an Intel Mac and an Apple-chip Mac on the older-Mac direct-download route, with their tools removed first. It also runs every Monday, to catch outside changes (like a new Python or Node release) early. The badge at the top of this page shows the latest result; a green tick means every tool installed and worked in a fresh window. To run it on demand: **Actions** tab → **Test setup scripts** → **Run workflow**.

**By hand:** run [docs/MANUAL-VM-TEST.md](docs/MANUAL-VM-TEST.md) on a clean VM (~30 min — has caught real bugs). Found a bug? [Open an issue](https://github.com/bigai-dev/vc-installation-script/issues) with the log, a screenshot of the final table, and the OS version.

</details>

---

**VIBE CODING ACADEMY — OFFICIAL SETUP**  
© 2026 Vibe Coding Academy. All Rights Reserved.  
For authorised Vibe Coding Academy participants only.  
Unauthorised redistribution, resale, rebranding, reproduction,  
or use in third-party training is prohibited.  
Origin ID: VCA-2026-09-A7F3C8
