# Docker
dockerrmf() {
  docker rm -vf $(docker ps -a -q)
}
dockerrmif() {
  docker rmi -f $(docker images -a -q)
}
dockernuke() {
  local prefix=$1
  local -a containers images volumes networks

  if [[ -z "$prefix" ]]; then
    docker stop $(docker ps -aq) 2>/dev/null
    docker rm $(docker ps -aq) 2>/dev/null
    docker rmi $(docker images -aq) 2>/dev/null
    docker volume rm $(docker volume ls -q) 2>/dev/null
    docker network rm $(docker network ls -q) 2>/dev/null
    docker system prune -a --volumes -f
    return
  fi

  containers=(${(@f)$(docker ps -a --format '{{.ID}} {{.Names}}' | awk -v prefix="$prefix" 'index($2, prefix) == 1 { print $1 }')})
  if (( ${#containers[@]} )); then
    docker stop "${containers[@]}" 2>/dev/null
    docker rm "${containers[@]}" 2>/dev/null
  fi

  images=(${(@f)$(docker image ls --format '{{.Repository}}:{{.Tag}} {{.ID}}' | awk -v prefix="$prefix" 'index($1, prefix) == 1 { print $2 }' | awk '!seen[$0]++')})
  if (( ${#images[@]} )); then
    docker rmi "${images[@]}" 2>/dev/null
  fi

  volumes=(${(@f)$(docker volume ls --format '{{.Name}}' | awk -v prefix="$prefix" 'index($1, prefix) == 1 { print $1 }')})
  if (( ${#volumes[@]} )); then
    docker volume rm "${volumes[@]}" 2>/dev/null
  fi

  networks=(${(@f)$(docker network ls --format '{{.Name}}' | awk -v prefix="$prefix" 'index($1, prefix) == 1 { print $1 }')})
  if (( ${#networks[@]} )); then
    docker network rm "${networks[@]}" 2>/dev/null
  fi
}

# Git rebase progress
rprogress() {
  local RMD=$(git rev-parse --git-path 'rebase-merge/')
  local N=$(cat "${RMD}msgnum")
  local L=$(cat "${RMD}end")
  echo "${N}/${L}"
}

# Grep something over a git repository currently modified or added files. First paremter is the search term, the rest of
# them are regexp of ignored files.
gitg() {
  local term=$1

  shift
  local ignored_files=${(j:|:)${@}}

  git status --porcelain | awk 'match($1, "A|M"){print $2}' | rg -v "${ignored_files:-_}" | xargs rg $term
}

gitprune() {
  local list=/tmp/gitprune-branches
  local branch reason line
  local -A reasons excluded
  local -a parts branches

  while IFS= read -r branch; do
    [[ -n "$branch" ]] && reasons[$branch]="merged"
  done < <(git branch --format='%(refname:short)' --merged)

  while IFS=$'\x1f' read -r branch reason; do
    [[ "$reason" == "gone" ]] || continue
    if (( $+reasons[$branch] )); then
      reasons[$branch]="merged, upstream gone"
    else
      reasons[$branch]="upstream gone"
    fi
  done < <(git for-each-ref --format=$'%(refname:short)\x1f%(upstream:track,nobracket)' refs/heads/)

  excluded[master]=1
  excluded[main]=1
  while IFS= read -r branch; do
    [[ -n "$branch" ]] && excluded[$branch]=1
  done < <(git worktree list --porcelain | awk '/^branch / { sub("^refs/heads/", "", $2); print $2 }')

  {
    echo "# Remove lines for branches you want to keep, then save and quit."
    echo "# merged: already merged into HEAD"
    echo "# upstream gone: the remote branch no longer exists; it may not be merged"
    for branch in ${(ok)reasons}; do
      (( $+excluded[$branch] )) && continue
      printf '%-60s # %s\n' "$branch" "${reasons[$branch]}"
    done
  } > "$list"

  vi "$list"

  while IFS= read -r line; do
    parts=(${=line})
    (( ${#parts} )) || continue
    [[ "${parts[1]}" == \#* ]] && continue
    branches+=("${parts[1]}")
  done < "$list"

  if (( ${#branches} )); then
    git branch -D "${branches[@]}"
  fi
}

# Help stuff
cheat() {
  curl "https://cheat.sh/$1"
}
remove-tonidebug() {
  rg "tonidebug" . --files-with-matches | xargs sed -i '' '/tonidebug/d'
}

# Append automatically % to numbers in fg and bg
fg() {
    if [[ $# -eq 1 && $1 = - ]]; then
        builtin fg %-
    else
        builtin fg %"$@"
    fi
}

bg() {
    if [[ $# -eq 1 && $1 = - ]]; then
        builtin bg %-
    else
        builtin bg %"$@"
    fi
}

get-uuid() {
    system_profiler SPUSBDataType | sed -n -e '/iPad/,/Serial/p' -e '/iPhone/,/Serial/p'
}

plain-clipboard() {
    pbpaste | textutil -convert txt -stdin -stdout -encoding 30 | pbcopy
}

preman() {
    mandoc -T pdf "$(/usr/bin/man -w $@)" | open -fa Preview
}

copy-pr() {
    gh pr view --json url -q ".url" | pbcopy
}

update_code_agents() {
  local exit_code=0
  local npm_packages=(
    "@openai/codex@latest"
    "@github/copilot@latest"
    "cline"
  )

  if command -v npm >/dev/null 2>&1; then
    for pkg in "${npm_packages[@]}"; do
      echo "==> npm install -g ${pkg}"
      if ! npm install -g "${pkg}"; then
        echo "!! Failed to update ${pkg}"
          exit_code=1
      fi
    done
  else
    echo "npm not found; skipping npm-based agent updates."
  fi

  if command -v claude >/dev/null 2>&1; then
    echo "==> claude update"
    if ! claude update; then
      echo "!! Failed to update Claude CLI"
      exit_code=1
    fi
  else
    echo "claude CLI not found; skipping Claude update."
  fi

  return $exit_code
}

# Retries a command a with backoff.
#
# The retry count is given by ATTEMPTS (default 100), the
# initial backoff timeout is given by TIMEOUT in seconds
# (default 5), or the second argument to the function.
#
# Successive backoffs increase the timeout by ~33%.
#
# Beware of set -e killing your whole script!
retry() {
  local cmd="$1"
  local initial_wait=${TIMEOUT-"$2"}
  local max_retries=${ATTEMPTS-100}
  local attempt=1
  local wait_time=${initial_wait}

  if [ -z "$cmd" ] || [ -z "$initial_wait" ]; then
    echo "Usage: retry_with_exp_backoff <command> <initial_wait_time>"
    return 1
  fi

  while true; do
    echo "Attempt #$attempt:"
    if eval "$cmd"; then
      echo "Command succeeded."
      break
    else
      if [ "$attempt" -ge "$max_retries" ]; then
        echo "Max retries reached. Command failed."
        return -1
      else
        echo "Command failed. Retrying in $(printf "%.2f" $wait_time) seconds..."
        sleep $wait_time
        wait_time=$((wait_time * 1.33))
        attempt=$((attempt + 1))
      fi
    fi
  done
}

mkcd () {
  \mkdir -p "$1"
  cd "$1"
}

# Show help for custom dotfiles commands
dothelp() {
  echo "\033[1mCustom Commands:\033[0m"
  echo "  cheat <topic>       Get cheatsheet from cheat.sh"
  echo "  mkcd <dir>          Create and cd into directory"
  echo "  tempe [dir]         Create temp directory and cd into it"
  echo "  retry <cmd> <sec>   Retry command with exponential backoff"
  echo "  shttp [port]        Start simple HTTP server (default: 8000)"
  echo "  boop                Play sound based on last command status"
  echo "  plain-clipboard     Convert clipboard to plain text"
  echo "  preman <cmd>        Open man page as PDF in Preview"
  echo "  copy-pr             Copy current PR URL to clipboard"
  echo "  gitprune            Review and delete merged/upstream-gone branches"
  echo "  zsh-clean           Remove compiled .zwc files"
  echo ""
  echo "\033[1mFZF Commands:\033[0m (run 'fzfgit' for git-specific)"
  echo "  fkill [query]       Fuzzy kill processes"
  echo "  fvim [query]        Fuzzy find and open file in vim"
  echo "  fco [query]         Fuzzy checkout git branch/tag"
  echo "  fwo [query]         Fuzzy switch to git worktree"
  echo "  flog                Browse git commits"
  echo "  fstash              Browse and manage git stashes"
  echo ""
  echo "\033[1mMise Commands:\033[0m"
  echo "  vmi [lang]          Install language versions"
  echo "  vmc [lang]          Remove language versions"
}

# Clean compiled zsh files
zsh-clean() {
  find "$DOTFILES" -name "*.zwc" -delete
  rm -f ~/.zshrc.zwc
  echo "Compiled zsh files cleaned"
}

tempe () {
  cd "$(mktemp -d)"
  chmod -R 0700 .
  if [[ $# -eq 1 ]]; then
    \mkdir -p "$1"
    cd "$1"
    chmod -R 0700 .
  fi
}
