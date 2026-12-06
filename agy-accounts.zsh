# Antigravity CLI (agy) accounts on this machine: one home per extra Google account, like
# claude-accounts.zsh does for Claude. Plain `agy` stays your own login (in the keyring).
#
# agy keeps its login in the desktop keyring under one fixed entry (gemini/antigravity), and
# everything else in $HOME/.gemini; it has no config-dir setting. So an extra account runs agy with
# HOME=~/.agy-accounts/<name> and AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1, which keeps its login in a
# file in that home instead of the shared keyring entry.
#
# That home links back every entry of your real home (~/projects, ~/.config, ~/.ssh, ~/.gitconfig,
# ...), so the commands agy runs work as usual. In its .gemini only the login and the account's
# own state are its own (project, onboarding, logs); instructions, rules, memory, skills, plugins,
# settings, conversations and history are links into ~/.gemini, so a conversation started under
# one account resumes under any other.
#
#   agy_<name> [agy args]   agy as account <name> (one function per account)
#   agy_new <name>          add an account and sign it in
#   agy_list                accounts and who each one is signed in as
#   agy_rm <name>           remove an account and its login (shared parts stay in ~/.gemini)
#
# Needs zsh and the agy CLI (jq for the email in agy_list). Set AGY_ACCOUNTS_HOME before sourcing
# to keep the accounts elsewhere.

: ${AGY_ACCOUNTS_HOME:=$HOME/.agy-accounts}
# Entries of your home that are never linked into an account's home.
AGY_HOME_OWN=(.gemini .agy-accounts)
# Linked from ~/.gemini.
AGY_SHARED_GEMINI=(AGENTS.md GEMINI.md config settings.json antigravity)
# Linked from ~/.gemini/antigravity-cli. Anything else there is the account's own: the login,
# jetski_state.pbtxt, installation_id, log, crashes, and cache/ minus AGY_SHARED_CACHE.
AGY_SHARED_CLI=(
  conversations brain annotations implicit knowledge presence history.jsonl
  conversation_summaries.db jetbox_summaries_proto.pb settings.json hooks.json
  bin builtin mcp plugin_data updater last_check.timestamp
)
# Linked from ~/.gemini/antigravity-cli/cache. Not default_project_id.txt, onboarding.json or
# nux_state.json: those belong to the signed-in Google account.
AGY_SHARED_CACHE=(conversation_metadata.json last_conversations.json projects.json marketplaces CHANGELOG.md)

_agy_info() { print -r -- $'\e[0;32m[+]\e[0m' "$*" }
_agy_warn() { print -r -- $'\e[0;33m[!]\e[0m' "$*" }
_agy_die()  { print -r -- $'\e[0;31m[x]\e[0m' "$*" >&2; return 1 }

_agy_check_name() {
  [[ $1 =~ '^[A-Za-z0-9_-]+$' ]] || { _agy_die "Account names are letters, digits, _ and - (got '$1')"; return 1 }
  [[ $1 != (new|list|rm) ]] || { _agy_die "'$1' would replace agy_$1; pick another name"; return 1 }
}

# _agy_define <name>: the agy_<name> function.
_agy_define() { eval "agy_$1() { _agy_run $1 \"\$@\" }" }

# _agy_share <src> <dst>: dst becomes a link to src. agy saves some files by writing a new file
# over the old one, which replaces the link with the account's own copy: the newer of the two is
# kept as the shared one. A database is never moved (its -wal file sits next to the real one).
_agy_share() {
  local src=$1 dst=$2
  [[ -d ${src:h} ]] || return 0
  if [[ -L $dst ]]; then
    [[ -e $dst ]] || { rm -f $dst; [[ -e $src ]] && ln -s $src $dst }
    return 0
  fi
  if [[ -e $dst ]]; then
    if [[ $dst == *.db ]]; then
      _agy_warn "$dst is its own copy, not ~/.gemini's; merge it into $src and delete it"
      return 0
    fi
    if [[ ! -e $src ]]; then
      mv $dst $src
    elif [[ -f $dst && -f $src ]]; then
      if [[ $dst -nt $src ]]; then mv -f $dst $src; else rm -f $dst; fi
    else
      _agy_warn "$dst is its own copy, not ~/.gemini's; merge it into $src and delete it"
      return 0
    fi
  fi
  [[ -e $src ]] && ln -s $src $dst
  return 0
}

# _agy_link <dir>: build an account's home. Runs before every launch, so new entries of your
# home show up there and deleted ones go. Never replaces a real file at the top of that home.
_agy_link() {
  local dir=$1 src dst item cli=$1/.gemini/antigravity-cli
  for src in ~/*(DN); do
    (( ${AGY_HOME_OWN[(Ie)${src:t}]} )) && continue
    dst=$dir/${src:t}
    [[ -e $dst || -L $dst ]] || ln -s $src $dst
  done
  for dst in $dir/*(D@N); do
    [[ -e $dst ]] || rm -f $dst
  done
  mkdir -p $cli/cache
  for item in $AGY_SHARED_GEMINI; do _agy_share ~/.gemini/$item $dir/.gemini/$item; done
  for item in $AGY_SHARED_CLI; do _agy_share ~/.gemini/antigravity-cli/$item $cli/$item; done
  for item in $AGY_SHARED_CACHE; do _agy_share ~/.gemini/antigravity-cli/cache/$item $cli/cache/$item; done
}

_agy_run() {
  local dir=$AGY_ACCOUNTS_HOME/$1; shift
  [[ -d $dir ]] || { _agy_die "No account at $dir (agy_list lists them)"; return 1 }
  _agy_link $dir
  HOME=$dir AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1 agy "$@"
}

agy_new() {
  emulate -L zsh -o err_return -o pipe_fail
  local name=$1 dir=$AGY_ACCOUNTS_HOME/$1
  [[ -n $name ]] || { _agy_die "Usage: agy_new <name>"; return 1 }
  _agy_check_name $name
  [[ ! -e $dir ]] || { _agy_die "agy_$name already exists ($dir)"; return 1 }
  (( $+commands[agy] )) || { _agy_die "agy is not installed"; return 1 }
  mkdir -p -m 700 $AGY_ACCOUNTS_HOME
  mkdir -m 700 $dir
  _agy_link $dir
  _agy_define $name
  _agy_info "Sign in with the Google account for agy_$name, then /quit (agy_$name starts it again)"
  _agy_run $name
}

# _agy_login_file <dir>: the file AGY_CLI_FORCE_FILE_TOKEN_STORAGE makes agy keep the login in:
# antigravity-oauth-token, else any small file of the account's own (not a link into ~/.gemini)
# that holds an OAuth token.
_agy_login_file() {
  local cli=$1/.gemini/antigravity-cli file
  for file in $cli/antigravity-oauth-token(N.) $cli/*(N.L-65536); do
    [[ -L $file ]] && continue
    if [[ ${file:t} == antigravity-oauth-token ]] || grep -qE 'go-keyring-base64:|"refresh_token"' $file 2>/dev/null; then
      print -r -- $file
      return 0
    fi
  done
  return 1
}

# _agy_whoami <dir>: the email agy stored with the login, else "signed in".
_agy_whoami() {
  local file raw email
  file=$(_agy_login_file $1) || return 1
  raw=$(<$file)
  [[ $raw == go-keyring-base64:* ]] && raw=$(print -rn -- ${raw#go-keyring-base64:} | base64 -d 2>/dev/null)
  (( $+commands[jq] )) && email=$(print -r -- $raw | jq -r '.id_token_email // .token.id_token_email // empty' 2>/dev/null)
  print -r -- ${email:-signed in}
}

agy_list() {
  local dir who
  for dir in $AGY_ACCOUNTS_HOME/*(N/); do
    who=$(_agy_whoami $dir) || who="(not signed in: agy_${dir:t} to sign in)"
    printf '  %-16s %s\n' agy_${dir:t} "$who"
  done
}

# Deletes the account's home: its login and its own files. Everything else there is only a link
# (rm doesn't follow them), so your home and ~/.gemini stay as they are.
agy_rm() {
  emulate -L zsh -o err_return -o pipe_fail
  local name=$1 dir=$AGY_ACCOUNTS_HOME/$1 ok
  [[ -n $name ]] || { _agy_die "Usage: agy_rm <name> (agy_list lists them)"; return 1 }
  [[ $name =~ '^[A-Za-z0-9_-]+$' ]] || { _agy_die "No account agy_$name"; return 1 }
  [[ -d $dir ]] || { _agy_die "No account agy_$name (agy_list lists them)"; return 1 }
  read -r "ok?Remove agy_$name and its login from this machine? Type '$name' to confirm: "
  [[ $ok == "$name" ]] || { _agy_warn "Not removed"; return 1 }
  rm -rf -- $dir
  (( $+functions[agy_$name] )) && unfunction agy_$name
  _agy_info "Removed agy_$name"
}

() {
  local dir
  for dir in $AGY_ACCOUNTS_HOME/*(N/); do
    _agy_check_name ${dir:t} 2>/dev/null && _agy_define ${dir:t}
  done
}
