# Claude accounts on this machine: one config dir per extra Claude account.
# Only the login is per account (.credentials.json, .claude.json, plus what claude.ai pushes to
# that account: skills/synced, plugins/synced, org policy). Conversations, history, plans,
# settings, CLAUDE.md, agents, your skills and plugins are links into ~/.claude, so a session started
# under one account resumes under any other. Plain `claude` stays your own ~/.claude account.
#
#   cc_<name> [claude args]   claude as account <name> (one function per account)
#   cc_new <name>             add an account and sign it in
#   cc_list                   accounts and who each one is signed in as
#   cc_rm <name>              remove an account and its login (shared parts stay in ~/.claude)
#
# Needs zsh, jq and the claude CLI. Set CC_HOME before sourcing to keep the accounts elsewhere.

: ${CC_HOME:=$HOME/.claude-accounts}
# Linked from ~/.claude as a whole.
CC_SHARED=(projects history.jsonl file-history plans tasks CLAUDE.md settings.json agents)
# Linked entry by entry, minus synced/ (what claude.ai pushes to the signed-in account).
CC_SHARED_EACH=(skills plugins)

_cc_info() { print -r -- $'\e[0;32m[+]\e[0m' "$*" }
_cc_warn() { print -r -- $'\e[0;33m[!]\e[0m' "$*" }
_cc_die()  { print -r -- $'\e[0;31m[x]\e[0m' "$*" >&2; return 1 }

_cc_check_name() {
  [[ $1 =~ '^[A-Za-z0-9_-]+$' ]] || { _cc_die "Account names are letters, digits, _ and - (got '$1')"; return 1 }
  [[ $1 != (new|list|rm) ]] || { _cc_die "'$1' would replace cc_$1; pick another name"; return 1 }
}

# _cc_define <name>: the cc_<name> function.
_cc_define() { eval "cc_$1() { _cc_run $1 \"\$@\" }" }

# _cc_link <dir>: link the shared parts of ~/.claude into an account dir. Runs before every
# launch, so new skills show up there and deleted ones go. Never replaces a real file.
_cc_link() {
  local dir=$1 item src dst
  for item in $CC_SHARED; do
    src=~/.claude/$item dst=$dir/$item
    [[ -e $src && ! -L $dst ]] || continue
    if [[ -e $dst ]]; then
      _cc_warn "$dst is its own copy, not ~/.claude's; merge it into $src and delete it"
    else
      ln -s $src $dst
    fi
  done
  for item in $CC_SHARED_EACH; do
    mkdir -p $dir/$item
    for src in ~/.claude/$item/*(DN); do
      dst=$dir/$item/${src:t}
      [[ ${src:t} == synced || -e $dst || -L $dst ]] || ln -s $src $dst
    done
    for dst in $dir/$item/*(D@N); do
      [[ -e $dst ]] || rm -f $dst
    done
  done
}

# _cc_seed_config <dir>: your MCP servers and trusted folders from ~/.claude.json, so an account
# doesn't ask about them again. The account's own entries win.
_cc_seed_config() {
  local file=$1/.claude.json
  local -a host=(--argjson host '[{}]')
  [[ -s ~/.claude.json ]] && host=(--slurpfile host ~/.claude.json)
  [[ -s $file ]] || print '{}' > $file
  ( umask 077; jq $host '
    .hasCompletedOnboarding = true
    | .mcpServers = (($host[0].mcpServers // {}) + (.mcpServers // {}))
    | .projects = (($host[0].projects // {}) + (.projects // {}))
  ' $file > $file.tmp ) && mv $file.tmp $file
  chmod 600 $file
}

_cc_run() {
  local dir=$CC_HOME/$1; shift
  [[ -d $dir ]] || { _cc_die "No account at $dir (cc_list lists them)"; return 1 }
  _cc_link $dir
  CLAUDE_CONFIG_DIR=$dir claude "$@"
}

cc_new() {
  emulate -L zsh -o err_return -o pipe_fail
  local name=$1 dir=$CC_HOME/$1
  [[ -n $name ]] || { _cc_die "Usage: cc_new <name>"; return 1 }
  _cc_check_name $name
  [[ ! -e $dir ]] || { _cc_die "cc_$name already exists ($dir)"; return 1 }
  (( $+commands[claude] )) || { _cc_die "claude is not installed"; return 1 }
  (( $+commands[jq] )) || { _cc_die "jq is not installed"; return 1 }
  mkdir -p -m 700 $CC_HOME
  mkdir -m 700 $dir
  _cc_seed_config $dir
  _cc_link $dir
  _cc_define $name
  _cc_info "Sign in with the Claude account for cc_$name"
  CLAUDE_CONFIG_DIR=$dir claude auth login
}

# Who an account is comes from its .claude.json (the login itself is in .credentials.json on
# Linux, in the Keychain on macOS).
cc_list() {
  local dir who
  for dir in $CC_HOME/*(N/); do
    who=$(jq -r '[.oauthAccount.emailAddress, .oauthAccount.organizationName] | map(select(.)) | join(" · ")' $dir/.claude.json 2>/dev/null)
    [[ -n $who ]] || who="(not signed in: cc_${dir:t} then /login)"
    printf '  %-16s %s\n' cc_${dir:t} "$who"
  done
}

# Deletes the account dir: its login and its own files. The shared parts are only links there,
# so conversations, skills and settings stay in ~/.claude.
cc_rm() {
  emulate -L zsh -o err_return -o pipe_fail
  local name=$1 dir=$CC_HOME/$1 ok
  [[ -n $name ]] || { _cc_die "Usage: cc_rm <name> (cc_list lists them)"; return 1 }
  _cc_check_name $name
  [[ -d $dir ]] || { _cc_die "No account cc_$name (cc_list lists them)"; return 1 }
  read -r "ok?Remove cc_$name and its login from this machine? Type '$name' to confirm: "
  [[ $ok == "$name" ]] || { _cc_warn "Not removed"; return 1 }
  rm -rf -- $dir
  (( $+functions[cc_$name] )) && unfunction cc_$name
  _cc_info "Removed cc_$name"
}

() {
  local dir
  for dir in $CC_HOME/*(N/); do
    _cc_check_name ${dir:t} 2>/dev/null && _cc_define ${dir:t}
  done
}
