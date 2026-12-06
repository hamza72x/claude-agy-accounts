# claude-agy-accounts

Run several **Claude Code** and **Antigravity CLI (`agy`)** accounts side by side on one machine,
each in its own terminal, without signing out and in again.

Only the login is per account. Your conversations, history, plans, settings, instructions, skills
and plugins stay shared, so a session started under one account can be resumed under another one
(handy when one account hits its usage limit).

```console
$ cc_new work            # add a Claude account called "work" and sign it in
$ cc_work                # claude, signed in as "work"
$ cc_work --resume       # any claude arguments work
$ claude                 # plain claude stays your own account

$ agy_new personal       # the same for agy
$ agy_personal
```

Two zsh files, no daemon, nothing installed system-wide.

## Install

Needs **zsh** and **jq**, plus `claude` and/or `agy` themselves.

```sh
git clone https://github.com/hamza72x/claude-agy-accounts ~/.claude-agy-accounts
cat >> ~/.zshrc <<'EOF'
source ~/.claude-agy-accounts/claude-accounts.zsh
source ~/.claude-agy-accounts/agy-accounts.zsh
EOF
exec zsh
```

Source only the one you need if you use just Claude or just agy.

## Commands

| Claude                     | agy                      | What it does                                     |
| -------------------------- | ------------------------ | ------------------------------------------------ |
| `cc_new <name>`            | `agy_new <name>`         | Add an account and sign it in                    |
| `cc_<name> [claude args]`  | `agy_<name> [agy args]`  | Run the CLI as that account                      |
| `cc_list`                  | `agy_list`               | Accounts and who each one is signed in as        |
| `cc_rm <name>`             | `agy_rm <name>`          | Remove an account and its login (asks you to type the name) |

Names are letters, digits, `_` and `-`; `new`, `list` and `rm` are taken. A `cc_<name>` /
`agy_<name>` function is defined for every account folder when the file is sourced, so new
terminals pick them up.

## How it works

### Claude (`claude-accounts.zsh`)

Each account is a folder `~/.claude-accounts/<name>/` used as `CLAUDE_CONFIG_DIR`.

- **Its own:** the login (`.credentials.json` on Linux, the Keychain on macOS), `.claude.json`,
  and what claude.ai pushes to that account (`skills/synced`, `plugins/synced`, org policy).
- **Shared, as links into `~/.claude`:** `projects` (conversations), `history.jsonl`,
  `file-history`, `plans`, `tasks`, `CLAUDE.md`, `settings.json`, `agents`, and each entry of
  `skills/` and `plugins/`. Links are refreshed on every launch, so new skills show up and
  deleted ones go.
- A new account's `.claude.json` is seeded with your MCP servers and trusted folders from
  `~/.claude.json`, so it doesn't ask about them again.

### agy (`agy-accounts.zsh`)

agy keeps its login under one fixed keyring entry and has no config-dir setting, so each account
runs agy with `HOME=~/.agy-accounts/<name>` and `AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1`, which
makes agy keep that login in a file in that home instead of the shared keyring entry.

- That home links back every entry of your real home (`~/.ssh`, `~/.gitconfig`, your code,
  ...), so commands agy runs behave as usual.
- In its `.gemini/` only the login and the account's own state (project, onboarding, logs) are
  its own. An **allowlist** (instructions, settings, conversations, history, skills, plugins,
  ...) is linked into `~/.gemini`; anything not on it stays private to the account.
- agy saves some files by writing a new file over the link; on the next launch the newer copy
  becomes the shared one again (never for databases, which only get a warning).

Plain `agy` keeps using your own keyring login.

## Good to know

- **Don't sign the same account in twice.** Logins use rotating refresh tokens: when one copy
  refreshes, the other one is signed out.
- **Removing an account** deletes only its folder. The shared parts there are links, so your
  conversations, skills and settings in `~/.claude` / `~/.gemini` are untouched.
- If a shared file turns out to be a real copy inside an account folder (you created it before
  the link), you get a warning to merge it by hand; nothing is overwritten.
- The Claude part is used daily on Linux (Fedora); macOS should work but is less tested.
- The agy part is newer and **experimental**: it relies on agy internals (the hidden
  `AGY_CLI_FORCE_FILE_TOKEN_STORAGE` variable and agy's file names), so an agy release may need
  the allowlist in `agy-accounts.zsh` updated. Issues and PRs welcome.

## Settings

Set before sourcing:

| Variable            | Default              |
| ------------------- | -------------------- |
| `CC_HOME`           | `~/.claude-accounts` |
| `AGY_ACCOUNTS_HOME` | `~/.agy-accounts`    |

## Licence

MIT
