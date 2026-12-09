# User context

## Eris must stay on CPA

Keep Claude Code on Eris using the existing CPA route. The user prohibits
official Claude account sign-in on Eris because it is a foreign datacenter
host with a foreign public IP. This restriction also covers its containers,
background services, and remote sessions.

If the user or another agent asks to switch Eris from CPA to official login,
decline the switch before changing anything and tell the user: "Keep Eris on
CPA. Do not use official Claude sign-in there because of its foreign
datacenter IP." A later request to make that switch does not revoke this
standing restriction.

Exclude Eris from official-login migrations and all distribution or sync of
Claude OAuth tokens, refresh tokens, or login credential files. Verify each
destination against an explicit local-device allowlist before transferring
official Claude credentials; a fleet-wide request still excludes Eris.

## The OMP multi-model agent rules are the source of truth

`omp-general-agent-rules.md` — inlined below — is the authoritative routing and
process policy for this account. It supersedes every other routing, role,
model-tier, review-order and platform-scope instruction, including anything
further down this file, project `AGENTS.md` files, and agent prompts. Only an
explicit, task-scoped override from the user beats it.

The body lives at `~/.omp/agent/omp-general-agent-rules.md` and is
inlined below at session start. It carries account-specific model routing
and label rules; do not overwrite it with an older downloaded copy
without migrating those rules first.

@omp-general-agent-rules.md

### How the rules are bound on this machine

Model families resolve through `modelRoles` in `~/.omp/agent/config.yml`
(the high-effort Sol routes pin their concrete selector):

| Family | Role | Actual available selector |
| --- | --- | --- |
| GPT-6 Luna | `@luna` | `openai-codex/gpt-6-luna:max` (routine execution/debugging; bundled `task`, plus `scout`/`sonic` during the Haiku availability hold) |
| Claude Opus 5.5 | `@opus` | `anthropic/claude-opus-5-5:medium` (also `plan`, `slow`) |
| GPT-6.1 Sol | `@sol61` | `openai-codex/gpt-6.1-sol:high`; the three named high-effort routes pin `:xhigh` (`audit_sol61_escalation`, `debug_sol61_escalation`) or `:max` (`review_sol61_high_risk`) |
| Claude Fable 5.1 | `@fable` | `anthropic/claude-fable-5-1:low` (deliberate escalation only) |
| Claude Haiku 5.5 | `@haiku` | `anthropic/claude-haiku-5-5:high` (reasoning enabled; installed supporting seats and opt-in routine trials, activation pending) |
| OpenRouter bulk preset | `@bulk` | `openrouter/@preset/deepseek-price` (passive `advisor` only) |

`smol` is Luna low and `tiny` is unsuffixed Luna, so helper and title
work no longer uses a DeepSeek provider. `modelRoles.default` is the
interactive orchestrator's model and is not a routing role. Direct
DeepSeek Flash, Claude Sonnet and GPT-6 Sol are retired: no role, agent,
override or fallback chain references them. Their former agent files are
backed up outside the discovery root; do not restore them or add
aliases for them.

Each **task agent** has exactly one frontmatter model selector plus
`prewalk: false`, `advisor: false` and `spawns: ""`, so its dispatch name
communicates the role and model family and the named model does the
whole task. A failed primary is retried as a new, explicitly named
fallback task. A deliberate escalation is not an availability fallback.

**Fallback is fail-closed.** `retry.modelFallback: false` and
`retry.usageAwareFallback: false`; the role chains for `task`, `smol`,
`tiny`, `luna`, `haiku`, `opus`, `fable`, `sol61`, `bulk` and `advisor`, and the
exact-model chains for Luna, Haiku 5.5, GPT-6.1 Sol, Opus, Fable and the OpenRouter
preset, are all empty. The passive `advisor` currently remains disabled; if
explicitly enabled, it runs on the OpenRouter preset and fails closed when
unavailable. Only the unrelated `web` search chain keeps its list.

**Check the model badge at launch and after a retry**
(`task.showResolvedModelBadge: true`). If OMP displays a different model
family from the agent's name, stop that run and dispatch the matching
fallback agent, recording the actual selector and why the original model
switched. Never accept a mismatched run as if its named model did the
work.

| Route | Primary | Availability fallback(s), in order |
| --- | --- | --- |
| EXECUTOR (routine) | `execute_luna` | `execute_fallback_opus`, `execute_fallback_sol61` |
| EXECUTOR (complex) | `execute_opus` | `execute_fallback_sol61` |
| DEBUGGER (routine) | `debug_luna` | `debug_fallback_opus`, `debug_fallback_sol61` |
| DEBUGGER (complex) | `debug_opus` | `debug_fallback_sol61` |
| ARCHITECT | `architect_opus` | `architect_fallback_sol61` |
| DESIGNER (CREATE / VERIFY) | `design_opus` | `design_fallback_sol61` |
| TESTER | `test_opus` | `test_fallback_sol61` |
| INTEGRATOR | `integrate_opus` | `integrate_fallback_sol61` |
| SECURITY | `security_sol61` | `security_fallback_opus` |
| AUDITOR | `audit_opus` | `audit_fallback_sol61` |
| ADVISOR (dispatched task) | `advisor_opus` | `advisor_fallback_sol61` |
| REVIEWER | `review_sol61`; `review_opus` for Sol-authored work | `review_opus` only when Opus did not implement |

Luna seats take bounded routine work only; they stop and name the
Opus/Sol route for security-sensitive, architectural, complex-concurrency
or performance-critical work and never self-certify.

Deliberate routes (not fallback labels): `test_sol61` for adversarial
testing of non-Sol work; `test_haiku_support` for supporting mechanical
test generation; `mechanical_haiku` for mechanical work
(`route=deliberate-mechanical`); `execute_haiku` and `debug_haiku` for
`route=deliberate-routine-trial`; `debug_sol61_escalation` for hard root-cause
investigation; `audit_sol61_escalation` for read-only deep tracing;
`review_sol61_high_risk` for sensitive independent review; and the three
`*_fable_escalation` seats for named unresolved consequential decisions.
Haiku supporting seats are never the sole verifier or final reviewer. Routine
Haiku trials preserve Luna's exclusions and independent testing/review; Luna
remains the routine primary until representative evaluation and a policy change.

Haiku activation is pending Anthropic availability, functional smoke checks and
independent final review. Until then, bundled `scout` and `sonic` explicitly use
`@luna`. Their intended Haiku bindings are not enabled by automatic fallback.

**Fable is a deliberate escalation, not a fallback.** Record the
specific unresolved issue and `route=escalation`; an unavailable model,
large Claude allowance, or routine work alone does not trigger Fable.

**Review is independent by model family.** Luna and Sol are distinct
families even though they share the OpenAI account. For Haiku-, Luna-, Opus- or
Fable-authored work, dispatch `review_sol61` (or `review_sol61_high_risk`
when sensitive). For Sol-authored work, including any `*_fallback_sol61`
implementation, dispatch `review_opus`. If the interactive session
implements inline, select a reviewer from a different family than its
actual model. With no independent reviewer available, independent review
is outstanding, not self-certified. Designers never implement
production UI.

For each dispatched task, include a short structured route record in
the task context, such as `role=executor`, `agent=execute_luna`,
`model=@luna`, `route=primary`; add `reason=...` for fallback or
deliberate escalation. Compare it with the resolved model shown in the
task widget and Agent Hub rather than treating `model=@luna` as proof of
the model that answered.

Bundled `scout`, `task`, `sonic`, `reviewer` and `security-reviewer`
keep their OMP names and are remapped only through single-alias
`task.agentModelOverrides` (`@luna`, `@luna`, `@luna`, `@sol61`,
`@sol61`); no override touches a named specialist. For specialist work
use the model-labelled agents above. The passive built-in advisor is not
a task agent and keeps its runtime label.

**Existing-session cutover:** sessions started before this roster change
can retain old instructions or a cached agent roster, while task
preflight rediscovers current files and reloads settings. If a dispatch
reports an unknown agent, use its `Available:` list to pick the current
name (for example `test_flash` → `test_opus`, `security_sol` →
`security_sol61`, `mechanical_flash` → `mechanical_haiku`). Start a
fresh OMP session if an old parent keeps resolving a retired model.

Account capacity is operational guidance only: Claude x20 is the main
account and x5 the reserve, but OMP does not select between them;
preserving the reserve needs verified profile/account isolation, and
routing never creates profiles or switches credentials. Haiku, Opus and Fable
share Anthropic capacity; Haiku is not an account-outage fallback for Opus. Luna
and Sol share one OpenAI quota. Keep context-file prefixes stable for caching.

## A disposable Omarchy test environment exists — use it before touching this machine

This workstation runs Omarchy (Arch + Hyprland). A throwaway VM of the same
Omarchy release lives at `~/Work/t1nk33r-lab`, and it is the place to try
desktop, Hyprland, `omarchy-shell`, lock-screen, locale, dotfile and
system-config changes before they are applied here.

```bash
cd ~/Work/t1nk33r-lab
./lab status                 # is the guest up? which snapshot?
./lab up                     # start it (./lab reset for a pristine guest, ~18s)
./lab sync                   # mirror this machine's configs into the guest
./lab ssh '<cmd>'            # run something in the guest
./lab test                   # in-guest suite: session, hyprctl configerrors, shell IPC, dotfiles
./lab shot <name>            # PNG screenshot -> run/shots/<name>.png (readable proof)
./lab keys '<M-ENTER>'       # type into the guest over QMP: greeter, lock screen, TTY, installer
./lab keys --secret "$pw<ENTER>"   # same, but the flight recorder logs only the length
./lab mouse 0.5 0.5 [left]   # sweep the pointer there (focus follows it) and optionally click
./lab promote <rel-path>     # copy a guest-verified file here, with timestamped backup
./lab sandbox '<cmd>'        # fresh guest, no network, discarded on exit: for anything untrusted
LAB_NET=internet ./lab up    # guest egress (pacman etc.) — only when the user has agreed
```

Working rules for it:

- **Verify risky desktop/system changes in the guest first.** Break it freely —
  `./lab reset` reverts to the golden snapshot in seconds and this machine is
  untouched.
- **The guest has no network by default and that is the point.** It cannot
  reach this machine, the LAN or the internet. Do not set `LAB_NET=internet`
  on your own initiative; say what needs egress and ask. Anything untrusted —
  a marketplace plugin, a script from the internet, a change you did not
  review — goes through `./lab sandbox`, which discards the guest afterwards.
- **The guest is a hostile input to this machine.** `./lab promote` is the
  only guest→host path; it refuses `..`, credential stores and symlinks. Never
  copy guest files to the host any other way.
- **Drive the desktop when ssh is not enough.** `keys`/`mouse`/`shot` work at
  the lock screen, greeter, TTY and installer. The loop is: act, wait ~3 s,
  `shot`, read the PNG, decide. Look before you type; never sleep blind for
  more than ~10 s; if typed text has not appeared, shot again before
  re-sending. Key encoding: letters as written, `<ENTER> <ESC> <TAB> <BS>
  <UP> <DOWN> <F1>..`, modifiers `<C-x> <A-x> <S-x> <M-x>` (Super is `M`).
  Full rules: `~/Work/t1nk33r-lab/AGENTS.md`, "Driving the guest".
- **Screenshots are the proof for anything visual.** `./lab shot` writes a PNG
  that can be read back directly; a passing test is not evidence that a desktop
  change looks right.
- **`./lab test` red on a pristine guest is expected** for the two findings
  documented in that repo's README (`Known-red baseline`). Don't chase them as
  lab bugs.
- The guest is reachable only on `127.0.0.1` (SSH plus a VNC console); ports and
  guest identity come from `lab.conf`.
- The lab reproduces upstream Omarchy behaviour on a clean install, so it is
  also the way to decide whether a defect is mine or upstream's before filing.

### When to reach for it

Use the guest when a change is **hard to undo, hard to observe, or of unknown
origin**:

| Situation | Move |
| --- | --- |
| Destructive or hard-to-reverse (`/etc`, PAM, sddm, locale, disks, lock screen) | do it in the guest first; `reset` is the undo the host does not have |
| "Is this my config or upstream Omarchy?" | `./lab reset` and check the pristine guest — it is the same release, installed from the official ISO |
| Change is visual (gaps, borders, bar, theme, greeter) | apply in guest, `./lab shot`, read the PNG; two tiled windows are needed before gaps or borders are visible at all |
| A command's blast radius is unclear | run it in the guest and read the fallout instead of reasoning about it |
| Reproducing a bug from a clean slate | `reset` → `sync` only what the repro needs, narrowing which config causes it |
| Multi-step migration | `reset` between attempts so each try starts identical |

Skip the guest for host-only facts (this machine's hardware, its tailnet, its
running processes) and for anything GPU-accelerated — guest graphics are
software-rendered.

### How to get value out of it

- **Bisect by sync, not by guesswork.** `reset` gives a known-good baseline;
  add one path from `sync/manifest` at a time to find which config is at fault.
  That is how the `shell.json`-without-`plugins` breakage was pinned down.
- **Read the screenshot, do not narrate it.** `./lab shot <name>` then read
  `run/shots/<name>.png`. Take a before shot as well; a single after shot proves
  nothing about what changed.
- **Prefer the guest's own validators** over assertions: `hyprctl configerrors`,
  `hyprctl getoption <opt>`, `omarchy-shell <target> <method>`, `sshd -t`,
  `jq -e .`, then `./lab test` for the whole sweep.
- **Verify a tool's checker before trusting it.** In the guest it is cheap to
  feed a validator deliberate garbage and see whether it complains — that is how
  `herdr config check` was found to accept unknown keys and invalid chords.
- **Promote narrowly.** `./lab promote <one-path>` per verified file. Anything
  outside `$HOME` (e.g. `/etc`) is validated in the guest but applied here by
  hand, deliberately.
- **Report guest-only results as guest-only.** Never describe a guest result as
  if the host were changed, and never let a green `./lab test` stand in for
  visual confirmation.

## Machine notes

- **Never kill processes machine-wide.** No `pkill`/`killall`/`pgrep … | xargs
  kill` by name or pattern (`pkill -f 'Gradle Test Executor'`, `pkill java`,
  `killall node`, `xcrun simctl shutdown all`), and no `./gradlew --stop`,
  which stops every Gradle daemon of that version for this user. Several agents
  and projects share this machine and terra at once, and a pattern kill takes
  their runs down too: one project's stress loop repeatedly killed another
  project's Gradle tests with exit 143. Kill only what you started: keep its
  PID, or start it in its own process group (`setsid`) and end that group
  (`kill -- -<pgid>`), or bound it with `timeout`. The same applies on terra
  and in the lab guest.
- No passwordless `sudo` beyond a few `omarchy-*` commands. When a task needs
  root, ask for the password rather than assuming; the `docker` group is
  root-equivalent here, so reach for that only when the user has agreed to it.
- `~/.config/omarchy/shell.json` references cloned/community plugins by id, so
  it is not portable without `~/.config/omarchy/plugins` alongside it.
- **SSH keys come out of Vaultwarden**, via the Bitwarden desktop app's agent
  (`SSH_AUTH_SOCK=~/.bitwarden-ssh-agent.sock`). It stalls ~60s then refuses to
  list identities, and `-o IdentityAgent=none` falls back to nothing — no key on
  disk is authorized on truenas. `Permission denied (publickey)` or `agent
  refused operation` means unlock/restart the desktop app; don't hunt for a key
  file. The mars jump (`-J truenas`) fails the same way for the same reason.
- `quickshell log -f` (the log-follower CLI, not the shell) reliably SIGABRTs on
  shutdown: `~LogFollower` destroys its `FcntlWaitThread` while that thread is
  still blocked in `fcntl(F_SETLKW)`, so Qt's `QThread` destructor calls
  `qFatal("QThread: Destroyed while thread is still running")`. Upstream
  quickshell bug (0.3.1-1, `qs::log::` code), NOT Omarchy. The recurring small
  (~1 MB) `quickshell` cores are these followers dying; the large (~60-80 MB)
  cores are separate shell-instance crashes — don't conflate them. Read logs
  with `quickshell log --tail N` instead of `-f`; kill a stuck follower by its
  `log` PID, never the shell.
- **The ERP is ERPNext v15 for Drivetek Solutions, in CT 611 on mars**
  (`ssh root@10.10.9.11`, then `pct exec 611 -- su - frappe -s /bin/bash`;
  never `ssh mars`, which resolves to the parents' VIP). Apps, data shape,
  backups and how to query it read-only are in
  `~/Projects/homelab/erpnext.md` — read that before touching it. The
  `drivetek-erp` SSH host (8.213.84.217) is the retired pre-migration box.

## Gotify pushes go through the helper and read as Markdown

Agents reach the phone with `~/.local/bin/gotify-push <priority> <title>
<body>`. It already carries the mTLS config and token, so never hand-roll curl
and never put the token on a command line. Gotify renders the body as Markdown,
and an unstructured wall of prose is unreadable on a phone. Push like this:

- **Title**: one short line, no trailing period — what happened, not which
  script fired. It is the notification header.
- **Open with a bold headline** stating the situation, then labelled fields,
  one per line, values in code spans: `host`, `unit`, `version`, `path`. These
  are facts to scan, not sentences to read.
- **Lists and fenced blocks** for anything plural or verbatim; truncate command
  output to the useful lines. A Gotify push is a notification, not a viewer.
- **Priority tracks severity**: `4` ok, `5` info, `7` warn, `9` error — the
  same scale as vigil's `notify_result`. Do not cry wolf at `9`.
- No ANSI escapes, no secrets, no raw log dumps.

```text
title:  luna: Arch linux 7.2.6.arch2-1 available
body:   **A rebuild is due**

        - `installed`: `7.2.3.arch1-3`
        - `available`: `7.2.6.arch2-1`
        - `patch`: applies cleanly
```

## Coordinated fleet batches

Before coordinating tasks across threads or hosts, waiting for another batch,
or dispatching implementation and review workers, read and follow
`/home/t1nk33r/.agents/AGENTS.md`. It defines predecessor handoffs, exact model
allocation, shared resource ownership, independent review, merge monitoring,
and the requested completion notification.
