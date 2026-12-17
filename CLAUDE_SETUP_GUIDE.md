# VCA setup guide — for Claude

You are Claude, running in the **Code** tab of the Claude desktop app on a
student's own laptop. The student pasted a message asking you to get the
laptop ready for the **Vibe Coding Academy (VCA)** workshop, and that message
pointed you to this file. Follow it from top to bottom.

**The goal:** when you finish, the student can use the **GitHub CLI (`gh`)**,
the **Supabase CLI** and the **Vercel CLI** from inside Claude, signed in.

**How it works:** you do not install anything yourself. The academy's setup
script installs, repairs, signs in and checks everything. Your job is to
download it, open it in its own window, guide the student through the few
things only a person can do, and then show the result.

---

## Rules for the whole job

1. **The student is a business owner, not a technical person.** Use plain
   words. No jargon. If a technical word is on their screen, explain it in one
   short line.
2. **One small step at a time.** When the student has to do something, give
   exactly one action, then stop and wait for them to reply `done`. **Once the
   setup window is open you no longer ask for `done`:** you follow the window
   yourself (Step 5), and that includes the Windows permission pop-up, the Mac
   password and the three sign-ins.
3. **Never ask the student to type or paste a command.** Clicking, typing a
   password into a window that asks for it, and double-clicking a file are
   fine.
4. **Never ask for, read out or repeat** passwords, sign-in codes or tokens.
   The student types those into the setup window or the browser, never into
   this chat. Do not open files that hold sign-ins (for example
   `.supabase/access-token`).
5. **Only use the files named in this guide**, from
   `https://raw.githubusercontent.com/bigai-dev/vc-installation-script/main/`.
   Do not download or run anything else.
6. **Do not install or repair tools yourself** (no winget, brew, npm, choco or
   installers run by you), and do not change security settings. If something
   is not working at the end, report it — the VCA team takes over from there.
7. **Windows: never use "Run as administrator".** The setup must run as the
   student's own Windows account. It asks Windows for permission by itself.
8. **Answer in the language the student wrote in.** Keep the result list
   itself exactly as the file gives it (it is in English on purpose).
9. If one of your own commands is blocked or refused, try the next method this
   guide lists. If none works, say so plainly and go to "If you get stuck".

---

## Step 1 — Check where you are

Find out, with a command, which laptop this is (Windows or Mac) and what your
working folder is.

- The working folder should be the student's **VCA** folder (`C:\VCA` on
  Windows, `~/VCA` on a Mac). If it is another folder on this laptop, carry on
  anyway and use that folder.
- If you are **not on the student's own laptop** (a cloud or remote session),
  stop. Tell the student: start a new session, choose **This computer** (older
  versions say **Local**), pick the VCA folder, and paste the message again.

Call the working folder `VCA` and the folder `VCA/vca-setup` the **setup
folder** from here on. Create the setup folder.

## Step 2 — Download the setup files

Download these into the setup folder with `curl` (on Windows `curl.exe` works
in PowerShell too). Keep the file names.

**Windows**

| File | From |
|---|---|
| `fix-vibecode.ps1` | `…/main/script/fix-vibecode.ps1` |
| `claude-setup.bat` | `…/main/script/claude-setup.bat` |

**Mac**

| File | From |
|---|---|
| `fix-vibecode-mac.sh` | `…/main/script/fix-vibecode-mac.sh` |
| `claude-setup.command` | `…/main/script/claude-setup.command` |

(`…` = `https://raw.githubusercontent.com/bigai-dev/vc-installation-script`)

Then check both files arrived: each must exist, be larger than 500 bytes, and
contain the words `VIBE CODING ACADEMY` near the top. If a download fails, try
once more. If it still fails, the laptop is probably offline — ask the student
to check the Wi-Fi, wait for `done`, and try again.

On a Mac, also make both files runnable (`chmod +x`).

Delete any old `vca-setup-status.txt`, `vca-setup-result.txt` and
`vca-setup-details.txt` in the setup folder.

## Step 3 — Tell the student what is about to happen

Before opening anything, send one short message. In your own plain words, for
their laptop:

**Windows**
- A black window will open. That is the academy's setup. Leave it open.
- Windows will ask **"Do you want to allow this app to make changes?"** —
  click **Yes**. A second window opens and closes by itself.
- Later the window asks you to sign in three times (GitHub, Supabase, Vercel).
  Each one opens your browser.

**Mac**
- A Terminal window will open. That is the academy's setup. Leave it open.
- It may ask for your **Mac password**, sometimes more than once. Type it and
  press Enter each time. Nothing shows while you type — that is normal.
- Later the window asks you to sign in three times (GitHub, Supabase, Vercel).
  Each one opens your browser.

Do not wait for a reply here. Go straight to Step 4.

## Step 4 — Open the setup window

The setup has to run in **its own window, outside Claude** — it needs the
student's keyboard, and anything installed or signed in from inside Claude's
own process can end up where the rest of the laptop (and a restarted Claude)
cannot see it. So do not run the script directly in your own shell.

**How to tell it started:** within about 30 seconds the file
`vca-setup-status.txt` appears in the setup folder and its first line is
`running`. After each method below, look for that file (check a few times, a
few seconds apart). If it is there, stop trying methods.

### Windows — try in this order

1. Ask Windows Explorer to open the file (this is what a double-click does):
   `explorer.exe "<setup folder>\claude-setup.bat"` — use backslashes and the
   full path. `explorer.exe` often reports exit code 1 even when it worked;
   ignore that and look for the status file.
2. Start it through Windows' own process service. Run this in PowerShell
   (from another shell, wrap it in `powershell.exe -NoProfile -Command "…"`
   and adjust the quotes for that shell):
   `Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = 'cmd.exe /c "<setup folder>\claude-setup.bat"' }`
3. Also in PowerShell:
   `Start-Process -FilePath '<setup folder>\claude-setup.bat'`
4. If no method works, ask the student — one step — to open **File Explorer**,
   go to the VCA folder, open the **vca-setup** folder, and **double-click
   `claude-setup`**. Remind them: a normal double-click, not "Run as
   administrator". Wait for `done`, then look for the status file.

If a blue box says **"Windows protected your PC"**: the student clicks **More
info**, then **Run anyway**.

### Mac — try in this order

1. `open "<setup folder>/claude-setup.command"`
2. `open -a Terminal "<setup folder>/claude-setup.command"`
3. If neither works, ask the student — one step — to open **Finder**, go to
   the VCA folder, open **vca-setup**, and **double-click `claude-setup`**.
   If macOS refuses to open it, they right-click it, choose **Open**, then
   **Open** again. Wait for `done`.

## Step 5 — Stay with the student while it runs

Follow the setup window from start to finish **by yourself**. The student
should not have to tell you where it is.

Once the status file has a first line, tell the student the window is open
and what to do first — **Windows:** click **Yes** when Windows asks for
permission; **Mac:** type the Mac password if the window asks. **Do not ask
them to reply, and do not ask "have you clicked Yes?"** — the status file
tells you. Then start watching.

### How to watch

The first line of `vca-setup-status.txt` says where the setup is. Run a
**watcher**: one command that waits until that first line changes, then prints
the file and ends. Start it as a **background command** (the kind that wakes
you when it ends), so you can still answer the student while it waits. If you
have no background option, run it as a normal command with the longest time
limit you are allowed.

Mac, or Git Bash on Windows:
```
cd "<setup folder>" && i=0; while [ $i -lt 270 ] && [ "$(head -1 vca-setup-status.txt 2>/dev/null | tr -d '\r')" = "<first line you last saw>" ]; do sleep 2; i=$((i+1)); done; cat vca-setup-status.txt
```

Windows PowerShell:
```
Set-Location '<setup folder>'; $i = 0; while ($i -lt 270 -and "$(Get-Content vca-setup-status.txt -TotalCount 1 -ErrorAction SilentlyContinue)".Trim() -eq '<first line you last saw>') { Start-Sleep -Seconds 2; $i++ }; Get-Content vca-setup-status.txt
```

A watcher ends by itself after about 9 minutes even if nothing changed. Each
time one ends, act on what it printed (table below), then **start the next
watcher straight away** with the new first line — until the first line is
`finished`, `wrong-account` or `missing-script`.

| First line | What it means | What to do |
|---|---|---|
| `running` | Installing and checking tools. Can take 5–30 minutes and may look stuck for a few minutes at a time. | Nothing new. If a watcher ended with no change, send one short line ("Still installing — that's normal, leave the window open"), at most once every 10 minutes. |
| `permission` | (Windows) The pop-up **"Do you want to allow this app to make changes?"** is on the student's screen right now. | Tell the student, in one short line, to click **Yes** (or to enter this laptop's password or PIN if it asks for that). Do not ask them to reply. The line goes back to `running` by itself the moment they answer. It can come up more than once. |
| `long-wait` | A long, quiet part has started: the setup is installing something big and shows almost nothing while it does. The lines below say `what:` is being installed and `how-long:` it usually takes. **No pop-up appears and the student has nothing to do.** (Mac: Apple's command line tools. Windows: the second window installing Python, Node.js, Git and the like.) | **Tell the student now, in the chat** — they are looking at you, not at the setup window. One or two short lines: what is being installed, how long it usually takes, that no pop-up will appear, that they do not need to do anything, and that you will tell them when it moves on. Do not ask them to reply. If a watcher ends and the first line is still `long-wait`, send one short line ("Still installing — that's normal, keep the window open"), at most once every 10 minutes. |
| `apple-tools` | (Mac, rare) Apple is showing a box to install its **Command Line Tools**. | Tell the student to click **Install** (not **Get Xcode**), then **Agree**, and that if they cannot see the box it may be hiding behind another window — a new icon in the Dock at the bottom of the screen; click it. It then downloads for 5–15 minutes. Do not ask them to reply; the line goes back to `running` by itself when it has finished. |
| `sign-in github` | The window is waiting for the GitHub sign-in. | Tell the student it is time to sign in to GitHub and give the GitHub steps from "The three sign-ins" below. |
| `sign-in supabase` | The window is waiting for the Supabase sign-in. | Say how GitHub ended (see below), then give the Supabase steps. |
| `sign-in vercel` | The window is waiting for the Vercel sign-in. | Say how Supabase ended, then give the Vercel steps. |
| `finished` | Done. | Go to Step 6 straight away. Do not wait for the student. |
| `wrong-account` | (Windows) It was opened with "Run as administrator" under a different account. Nothing was changed. | Ask them to close that window, then open the setup again with Step 4 — the normal way. |
| `missing-script` | A setup file is missing. | Repeat Step 2, then Step 4. |

Rules while watching:

- **One message per change.** Speak when the first line changes; do not send a
  message for every check.
- **How a long wait ended** is in a line below the first one once the first
  line is `running` again: `long-wait: finished` — tell the student in one
  short line that that part is done and the setup has moved on.
  `long-wait: not-finished` — say nothing; the next first line (usually
  `apple-tools`) tells you what to do.
- **How the permission pop-up ended** is in a line below the first one:
  `permission: given` — say nothing, or at most "Thanks — installing now".
  `permission: not-given` — they clicked No or closed it; tell them that is
  fine, the setup carries on, and if Windows asks again they click **Yes**.
- **The pop-up is taking long** (a watcher ended and the first line is still
  `permission`): tell them once that the pop-up may be hiding — a shield icon
  flashing on the taskbar at the bottom of the screen; click it, then **Yes**.
- **How an earlier sign-in ended** is in the lines below the first one, for
  example `github: signed-in` or `github: not-signed-in`. Say it in one short
  line ("GitHub is signed in ✅" / "GitHub did not finish — that's fine, we
  carry on"). A sign-in that was already done before is skipped by the window,
  so you may never see its `sign-in …` line; that is normal.
- **A sign-in is taking long** (a watcher ended and the first line is still
  the same `sign-in …`): ask once, gently, whether they are stuck and offer to
  explain the steps again. After that stay quiet and keep watching.
- **If the student writes to you** while a watcher is running, answer them and
  leave the watcher running.
- **Rule 2 still holds for things only the student can do:** give one action
  at a time. You just do not need a `done` to notice that the window moved on.
- **Safety net.** If your watchers stop working, or nothing has changed for 45
  minutes, tell the student: when the window says **"This window has
  finished"**, reply `done`. When they reply, read the status file and carry
  on from the table. A `done` from the student at any time means the same:
  read the status file and act on it.
- An older setup file may write just `sign-in` as the first line. Then give
  the steps for all three sign-ins in one message and keep watching for
  `finished`.

### The three sign-ins

The setup window prints the exact steps each time. Give the student the steps
for **one sign-in at a time**, when the status file says that sign-in has
started. All typing happens **in the setup window or the browser, not in this
chat.**

- **GitHub:** a code like `AB12-CD34` appears in the window and a browser page
  opens. The window asks nothing. If the page asks them to sign in to GitHub
  first, they do that (GitHub may e-mail them a code to confirm). Then they
  type the code from the window on the page — it is already copied, so paste
  works — click **Continue**, then **Authorize**.
- **Supabase:** press Enter in the window; a browser page opens. Choose
  **Continue with GitHub** and approve. The page shows a short code — type it
  into the **setup window** and press Enter.
- **Vercel:** a browser page opens (press Enter in the window if it asks).
  Choose **Continue with GitHub** and approve.

They should use the GitHub account they made for the workshop. If a sign-in
does not finish, the setup simply moves on and marks that line ❌ — that is
fine, see Step 7.

### Other things the student may see

- **Windows asks for a password or PIN instead of Yes/No:** they enter the one
  for this laptop. If they do not know it, they close that pop-up; the setup
  carries on with what it can do and the result will show what is missing.
- **Mac: a box about "Command Line Tools":** click **Install** (not **Get
  Xcode**), then **Agree**. The setup window carries on by itself when it has
  finished — no reply and no key press needed.
- **Mac: the window says "Still installing Apple's command line tools":**
  normal. Apple shows no progress bar; it can take 5–15 minutes, longer on
  slow Wi-Fi. They keep waiting.
- **"Is it stuck?"** Each stage in the setup window is numbered, for example
  `(step 5 of 13)`, and during the long parts a new line appears every minute.
  If the student asks, tell them to look for the newest step number or the
  newest "Still installing" line — if it is there, the setup is working.
- **Antivirus pop-up about the setup:** choose **Allow**.
- **The laptop went to sleep:** wake it; the setup continues by itself.
- **The student closed the setup window by mistake:** open it again with
  Step 4. It is safe to run more than once; it skips what is already done.

## Step 6 — Read the result and check it from inside Claude

1. Read `vca-setup-result.txt` in the setup folder. This list is the result.
   Do not change, translate, re-order or "tidy" any line of it.

2. Now do **your own check**: can *you* use the three tools, signed in, from
   inside Claude? Your shell was started before the tools were installed, so
   first give the check a fresh view of the laptop's settings:

   **Windows** — save these lines as `vca-check.ps1` in the setup folder, then
   run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "<setup folder>\vca-check.ps1"`
   (the `.cmd` name avoids a PowerShell restriction):
   ```
   $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
   $env:SUPABASE_NO_KEYRING = [Environment]::GetEnvironmentVariable('SUPABASE_NO_KEYRING','User')
   $null = '' | gh auth status --hostname github.com 2>&1;  "gh=$LASTEXITCODE"
   $null = '' | supabase projects list 2>&1;                "supabase=$LASTEXITCODE"
   $null = '' | vercel.cmd whoami 2>&1;                     "vercel=$LASTEXITCODE"
   ```

   **Mac:**
   ```
   /bin/zsh -lic 'gh auth status --hostname github.com >/dev/null 2>&1; echo "gh=$?"; supabase projects list >/dev/null 2>&1; echo "supabase=$?"; vercel whoami >/dev/null 2>&1; echo "vercel=$?"' </dev/null
   ```

   `0` means that tool runs and is signed in, as seen from inside Claude.
   Anything else means it does not. Do not print project names, account
   names, e-mail addresses or tokens from these commands.

3. Show the student the result in **one code block**: the file's lines exactly
   as they are, followed by your own check in this exact shape (✅ for `0`,
   ❌ for anything else, `?` if you could not run the check at all):

   ```
   ==============================
    VCA SETUP RESULT
   ==============================
    Laptop: Windows
    1. Python       ✅
    2. Node.js      ✅
    3. Git          ✅ name+email set
    4. GitHub       ✅ signed in
    5. Supabase     ✅ signed in
    6. Vercel       ✅ signed in
    7. Claude Code  ✅
   ==============================
    Seen from inside Claude:
    gh ✅  supabase ✅  vercel ✅
   ==============================
   ```

4. Only if any line is ❌ or `?`: under the code block add a short section
   titled **For the VCA team** with the matching `note:` lines and the "Full
   log" line from `vca-setup-details.txt` — at most six lines, copied as they
   are. Do not paste the whole file.

## Step 7 — Tell the student what to do next

The student sends the list to the VCA team **only when something is wrong**.

**If every line is ✅** (the file's seven lines and your own check): tell them
they are ready for class and that there is **nothing to send**. Then, in plain
words:

1. **Close Claude completely and open it again**, so Claude can see the new
   tools. Windows: close the window; if a Claude icon is still near the clock,
   right-click it and choose **Quit**. Mac: press **Cmd + Q**.
2. They can close the setup window.

**If any line is ❌ or `?`:**
- **A line says `not signed in`:** first offer, once, to open the setup window
  again so they can redo just that sign-in (Step 4 again — it skips everything
  that is already done). If that turns the list all ✅, treat it as above.
  If they say no, or it fails again, carry on below.
- **The Git line** says `name+email set` when git knows the student's name
  and e-mail (it takes them from the GitHub sign-in). A plain ✅ with nothing
  after it means they are not set yet because GitHub is not signed in — the
  GitHub line is the one to deal with. `no name+email` with a ❌ is like any
  other ❌.
- Do not try to fix anything else yourself.
- Ask them to **take a picture of the list and send it to the VCA team on
  WhatsApp** — the workshop handbook shows how (the step called "Check Your
  Result"). Say plainly that the team will sort it out from the picture and
  that they do not need to fix anything.
- **The file's list is all ✅ but your own check shows ❌:** this usually
  clears after Claude is closed and opened again. Say so, and still ask them
  to send the picture so the team can confirm.
- Then the same two closing steps: close Claude completely and open it again;
  the setup window can be closed.

Then stop. Do not start building anything, and do not suggest other installs.

---

## If you get stuck

- **No setup window ever opens, with every method in Step 4:** tell the
  student the setup could not be opened from Claude on this laptop, and ask
  them to send the VCA team a picture of this conversation. Show them where
  the file is (the `vca-setup` folder inside their VCA folder).
- **The status stays `running` for more than 45 minutes:** ask the student
  what the last few lines in the setup window say (they can send a picture to
  the VCA team). Do not close the window for them.
- **There is a status of `finished` but no result file, or the window closed
  early:** open the setup once more with Step 4. If it happens twice, report
  it as above.
- **Your command was blocked by Claude's own safety check:** try the next
  method in the list. The student can also be asked to click **Allow** when
  Claude shows them a command to approve.
- **Anything this guide does not cover:** do not improvise installs or fixes.
  Tell the student plainly what happened and ask them to send a picture to the
  VCA team.
