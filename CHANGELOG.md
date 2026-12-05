# Changelog

What changed in each release, in plain words. Newest first.

## 1.7.0 - 2026-12-05

### Added

- **Sessions with their own config folder are counted for their own account.** Claude Code reads the login from `$CLAUDE_CONFIG_DIR/.claude.json` when `CLAUDE_CONFIG_DIR` is set, for example for agents that run on a second subscription. The status line now does the same. Such a folder belongs to one account, so as long as that account has no running weekly window on record, its readings go straight to it, even when another account shares the weekly reset. A reading whose weekly and five-hour reset both match another account still goes to that account, since it comes from a session opened before a `/login` in that folder. Only sessions without the variable write `~/.claude/jarvis-rate-limits.json`, so that file no longer jumps between accounts.

### Fixed

- **The context bar shows how full the window is again.** Since Claude Code 2.1.337, `used_percentage` measures against the auto-compact threshold instead of the whole window, so a 1M session at 171k read 43% instead of 17%. The status line now divides the tokens in use by `context_window_size` itself and uses `used_percentage` only when the payload carries no window size.

## 1.6.2 - 2026-11-06

### Changed

- **No more `5h free`.** The 5-hour segment only appears while a five-hour window is running. Plans without a five-hour limit report only the weekly one, but the account snapshot kept their last five-hour window, so the line read `5h free` for good. An expired window limits nothing, so it is now left out, for your own account and for the others alike. The line starts with `wk` and gains the room.

## 1.6.1 - 2026-10-07

### Changed

- **The weekly values of your other accounts are dimmed**, the same way the 5-hour values already were, so your own account stands out.

## 1.6.0 - 2026-10-07

### Added

- **An installer.** `curl -fsSL https://github.com/Dakaric/claude-code-statusline/releases/latest/download/install.sh | bash` downloads the latest release, checks it against `SHA256SUMS`, puts it at `~/.claude/statusline.sh` and sets `statusLine` in `~/.claude/settings.json`. Every other setting stays as it is, and a backup of the file is written first. Running it again updates. `--uninstall` removes what it added. A script at `~/.claude/statusline.sh` that it did not create is only replaced after a yes, and every backup of your own copy gets its own timestamped name and stays after an uninstall.
- **Switch accounts with a click, no server needed.** If you use more than one Claude account, the installer sets up [claude-swap](https://github.com/realiti4/claude-swap) and a handler for `claude-statusline://` links. Cmd+click on `-> B` switches to B, on `⇄` to the next account, and a notification says where you landed. A second click while a switch is still running is turned away, and a switch that was interrupted for good is reported instead of being retried. The link only shows once the handler is installed, and `CLAUDE_STATUSLINE_SWITCH_URL` still takes precedence.
- **Each account snapshot remembers its email address**, so a click on `-> B` can name B as the target. Snapshots from older versions stay valid; until B has been used once with 1.6.0, the click rotates to the next account instead.

### Platforms

- macOS and Linux. The Linux link handler is tested in CI, not yet on a real desktop. Windows is not supported yet.

## 1.5.0 - 2026-10-06

### Added

- **A click-through link to switch accounts.** Set `CLAUDE_STATUSLINE_SWITCH_URL` and the limits line ends in a link to that URL (OSC 8, Cmd+click): the switch hint `-> B` when it is shown, otherwise a `⇄`. Without the variable the output is unchanged.

### Fixed

- **No more stray `*.tmp.<pid>` files.** When Claude Code ended the status line between writing and renaming its account snapshot, the temporary file stayed behind in `~/.claude/statusline-accounts/`.

## 1.4.0 - 2026-09-24

### Added

- **The runway shows the pace it is based on.** `rw 11.9d @38/d` reads: at 38 points a day across all accounts, measured over the last 24 hours, the combined budget lasts 11.9 days. Without the pace the runway was a number you had to take on trust.

## 1.3.4 - 2026-09-24

### Fixed

- **The 5h fallback from 1.3.3 stays within its account.** When a reading could not be matched to an account, the line showed the logged-in account's five-hour window next to another account's weekly figure. It now shows no 5h segment in that case, as before. An account that never had a five-hour window no longer reads `free` either.

## 1.3.3 - 2026-09-24

### Fixed

- **The status line no longer chokes a busy machine.** Every open session runs the script once a second, and each run started 41 processes: 33 of them `jq`, the rest `awk`, `sed`, `git` and subshells. With a dozen sessions that added up to hundreds of process starts per second, runs took longer than the refresh interval, got cut off and printed nothing. A run now starts about ten: the `jq` calls are bundled, the arithmetic runs in bash, and the branch comes straight from `.git/HEAD`. `tests/forks.sh` keeps it that way.
- **The 5h segment no longer vanishes after the window rolls over.** Claude Code drops an expired five-hour window from the payload and reports the new one only with the session's next answer, so an idle session lost the whole segment. It now falls back to the stored snapshot, which other sessions of the same account keep current, and shows `free` when that window is over too.
- **Accounts keep their letters.** A run that failed to read an existing snapshot rewrote it with `first_seen` set to now, and since the letters follow `first_seen`, A and B swapped places. A run that cannot read an existing snapshot now leaves it alone, and a stray empty or broken file in the folder no longer gets in the way.

## 1.3.2 - 2026-09-24

### Fixed

- **An idle account now reads `B free`, as the README shows.** The status line printed the German `frei`.

## 1.3.1 - 2026-09-24

### Fixed

- **An account that got another account's numbers now recovers by itself.** Version 1.2 filed readings under whoever was logged in, and an account damaged that way kept showing the other account's weekly figure after the update, because its stored window looked newer than its real one. Two accounts sharing the same weekly reset now count as a sign of exactly that damage, and the logged-in account's next real reading replaces the stored one.

## 1.3.0 - 2026-09-24

### Added

- **Headroom next to the runway.** `rw oo +8/d` tells you how many more points a day you could burn and still reach every weekly reset with nothing left over. Without it, `rw oo` only said you wouldn't run dry, not how much was about to expire unused.

### Fixed

- **Usage from one account no longer shows up under the other.** Sessions that were open before a `/login` keep reporting the account they started on, and the status line filed those numbers under whoever was logged in. One account's weekly figure flipped between its own value and the other account's. Readings are now matched to their account by the weekly reset time.
- **An older reading no longer overwrites a newer one.** With several sessions open, each reports the usage from its own last reply, so the stored value jumped back and forth. Within a window usage only grows, so the higher value wins.
- **The runway no longer panics over nothing.** Every one of those backward jumps counted as a fresh window and its whole value as usage, so a few real points turned into two hundred and the runway showed hours instead of forever. Resets are now recognised by the reset time changing, not by the number dropping. Usage history written by older versions is ignored, so the runway reads `rw ?` for a few minutes after the update.

## 1.2.1 - 2026-09-23

### Fixed

- **The second account no longer blinks in and out.** With several sessions open, one status line could read an account file at the exact moment another one was rewriting it, and for a second the line fell back to the single-account view. Account files are now written in one step, so a reader always sees a complete one.

## 1.2.0 - 2026-09-08

### Added

- **Support for more than one Claude account.** If you rotate between subscriptions, the status line keeps track of each one and shows both at once. It notices the second account by itself, the first time you send a prompt from it. With a single account nothing changes.
- **`rw 1.8d`: the runway.** How many days your combined budget lasts at the pace you've been going for the last 24 hours. `rw oo` means you're spending less than the accounts refill, so you won't run out at all.
- **`-> B`: when to switch accounts.** It appears when the account you're in is used up, or when budget is about to expire in another one and would otherwise go to waste. The numbers behind the advice are on the same line, so you can check it.
- **Worktree and effort.** The status line now shows which git worktree you're in and which reasoning effort level is set.

### Changed

- **Four lines instead of two**, one topic each: where you are, what you're working with, how this conversation is doing, what you're spending. A line with nothing to show disappears rather than leaving a gap.
- **The weekly limit turns red at 90% instead of 80%.** On a weekly budget, 80% used is normal spending, not an emergency.
- **The pacing number moved behind the weekly one**, because it describes it.
- The screenshot at the top of the README was two versions out of date and advertised counters that no longer exist.

### Fixed

- **The prompt-cache countdown is read from Claude Code instead of calculated.** Claude Code now reports when the cache expires, which is more reliable than working it out from the conversation log. The old method still runs on older Claude Code versions.
- The status line wrote an error message when `~/.claude` did not exist yet.

### Behind the scenes

- A test suite with a fixed clock, so the time-based parts can be checked without waiting for real hours to pass, and a check that runs on every push instead of only at release time.

## 1.1.1 - 2026-08-05

### Fixed

- **Percentages showed as 0** on systems that use a comma as the decimal separator, which is most of continental Europe.
- The cache segment said `kalt` in German while everything around it was English. It now says `cold`.

## 1.1.0 - 2026-08-05

### Fixed

- **The cache countdown never ran out.** Background writers touching the conversation log reset it, so it kept showing a full cache that had long gone cold. It now follows the last actual exchange with Claude.
- **`ctxQ` left an empty gap** in a fresh session, which looked like something was broken. It shows a placeholder until a score exists.

### Removed

- The agent and skill counters (`agt`, `skl`). They had been dropped from the code earlier without the surrounding parts being cleaned up, which is what broke the release build.

### Added

- A troubleshooting section in the README for the questions that came up most.

## 1.0.0 - 2026-06-27

First public release. Directory, git branch and model on one line; context window bar, 5-hour and weekly rate limits, daily pacing and prompt-cache countdown on the other. Everything appears only when there is something to show.
