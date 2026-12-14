# fzfgit - shows a list of the following functions
fzfgit() {
  function echo_color() {
    local fn="$1"
    local desc="$2"
    local color="\033[0;90m"
    printf "${fn}: ${color}${desc}\033[0m\n"
  }
  echo_color "fbr" "checkout git branch (including remote branches)"
  echo_color "fco" "checkout git branch/tag, use -r to include remote branches"
  echo_color "fco_preview" "checkout git branch/tag with preview"
  echo_color "fwo" "switch to git worktree (cd into it)"
  echo_color "flog" "git commit browser"
  echo_color "fcoc" "checkout git commit"
  echo_color "fcs" "get git commit sha (ex: git rebase -i \`fcs\`)"
  echo_color "fstash" "list stashes - enter shows content, C-d diff against HEAD, C-b checks as branch"
  echo_color "ftags" "search ctags"
}

# fbr - checkout git branch (including remote branches)
fbr() {
  local branches branch
  branches=$(git branch --all | grep -v HEAD) &&
  branch=$(echo "$branches" |
           fzf-tmux --query "$1" -d $(( 2 + $(wc -l <<< "$branches") )) +m) &&
  git checkout $(echo "$branch" | sed "s/.* //" | sed "s#remotes/[^/]*/##")
}

# fco - checkout git branch/tag
fco() {
  local tags local_branches remote_branches tags_and_branches target selected query include_remotes arg

  include_remotes=0

  for arg in "$@"; do
    case "$arg" in
      -r)
        include_remotes=1
        ;;
      *)
        if [[ -z "$query" ]]; then
          query="$arg"
        else
          echo "Usage: fco [-r] [query]"
          return 1
        fi
        ;;
    esac
  done

  checkout_ref() {
    local ref="$1"
    local local_name

    if git show-ref --verify --quiet "refs/remotes/$ref"; then
      local_name="${ref#*/}"
      git checkout --track -b "$local_name" "$ref"
    else
      git checkout "$ref"
    fi
  }

  relative_path() {
    local target="$1" base="$2" rel=""
    local -a target_parts base_parts
    local common=0 i

    target_parts=("${(@s:/:)target}")
    base_parts=("${(@s:/:)base}")
    while (( common < ${#target_parts} && common < ${#base_parts} )) &&
          [[ "${target_parts[common+1]}" == "${base_parts[common+1]}" ]]; do
      (( common++ ))
    done
    for (( i = common + 1; i <= ${#base_parts}; i++ )); do
      rel+="../"
    done
    for (( i = common + 1; i <= ${#target_parts}; i++ )); do
      (( i > common + 1 )) && rel+="/"
      rel+="${target_parts[i]}"
    done
    print -r -- "${rel:-.}"
  }

  common_dir_prefix() {
    local -a paths common_parts parts
    local path count result

    paths=("$@")
    (( ${#paths} >= 2 )) || return
    common_parts=("${(@s:/:)paths[1]}")
    for path in "${paths[@]:1}"; do
      parts=("${(@s:/:)path}")
      count=0
      while (( count < ${#common_parts} && count < ${#parts} )) &&
            [[ "${common_parts[count+1]}" == "${parts[count+1]}" ]]; do
        (( count++ ))
      done
      (( count > 0 )) || return
      common_parts=("${(@)common_parts[1,count]}")
    done
    for path in "$paths[@]"; do
      parts=("${(@s:/:)path}")
      (( ${#parts} > ${#common_parts} )) || return
    done
    result="${(j:/:)common_parts}"
    [[ "$result" == *[^./]* ]] || return
    print -r -- "$result"
  }

  # Function to output colored tags
  get_tags() {
    local tag date_text dim=$'\x1b[90m' reset=$'\x1b[m'

    git for-each-ref --format=$'%(refname:short)\x1f%(creatordate:relative)' refs/tags/ |
      while IFS=$'\x1f' read -r tag date_text; do
        printf '3\t%s%-8s%s\t%-40s\t%s%-12s%s\n' \
          $'\x1b[31;1m' "tag" "$reset" "$tag" "$dim" "$date_text" "$reset"
      done
  }

  # Function to output local branches, labeled worktree, tracked, or local
  get_local_branches() {
    local branch upstream track worktree date_text color label detail current_root
    local worktree_prefix="" wt_path wt_display
    local -a worktree_displays
    local dim=$'\x1b[90m' reset=$'\x1b[m'

    current_root=$(git rev-parse --show-toplevel 2>/dev/null)
    if [[ -n "$current_root" ]]; then
      while IFS= read -r wt_path; do
        [[ -n "$wt_path" ]] || continue
        wt_display=$(relative_path "$wt_path" "$current_root")
        [[ "$wt_display" == "." ]] || worktree_displays+=("$wt_display")
      done < <(
        git worktree list --porcelain | awk '
          /^worktree / { path = substr($0, 10) }
          /^bare$/ { path = "" }
          /^$/ { if (path != "") print path; path = "" }
          END { if (path != "") print path }
        '
      )
      worktree_prefix=$(common_dir_prefix "${worktree_displays[@]}")
    fi

    while IFS=$'\x1f' read -r branch upstream track worktree date_text; do
      [[ -n "$branch" ]] || continue
      detail=""
      if [[ -n "$worktree" ]]; then
        color=$'\x1b[32;1m'
        label="worktree"
        if [[ -n "$current_root" ]]; then
          detail=$(relative_path "$worktree" "$current_root")
          if [[ -n "$worktree_prefix" && "$detail" == "$worktree_prefix/"* ]]; then
            detail="…/${detail#$worktree_prefix/}"
          fi
        else
          detail=${worktree/#$HOME/~}
        fi
        [[ -n "$track" ]] && detail="$detail ($track)"
      elif [[ -n "$upstream" ]]; then
        color=$'\x1b[36;1m'
        label="tracked"
        detail="$track"
      else
        color=$'\x1b[34;1m'
        label="local"
      fi
      printf '1\t%s%-8s%s\t%-40s\t%s%-12s%s\t%s\n' \
        "$color" "$label" "$reset" "$branch" "$dim" "$date_text" "$reset" "$detail"
    done < <(git for-each-ref --format=$'%(refname:short)\x1f%(upstream:short)\x1f%(upstream:track,nobracket)\x1f%(worktreepath)\x1f%(committerdate:relative)' refs/heads/ | sort)
  }

  # Function to output only remote branches that do not already exist locally
  get_remote_branches() {
    local branch short_name date_text dim=$'\x1b[90m' reset=$'\x1b[m'

    while IFS=$'\t' read -r branch short_name date_text; do
      [[ -n "$branch" ]] || continue
      printf '2\t%s%-8s%s\t%-40s\t%s%-12s%s\n' \
        $'\x1b[34;1m' "remote" "$reset" "$branch" "$dim" "$date_text" "$reset"
    done < <(
      awk -F '\t' '
          NR == FNR {
            if ($0 != "") {
              local[$0] = 1
            }
            next
          }
          $1 ~ /\/HEAD$/ { next }
          $1 !~ /\// { next }
          !($2 in local) { print $1 "\t" $2 "\t" $3 }
        ' \
        <(git for-each-ref --format='%(refname:short)' refs/heads/ | sort) \
        <(git for-each-ref --format=$'%(refname:short)\t%(refname:lstrip=3)\t%(committerdate:relative)' refs/remotes/ | sort)
    )
  }

    # Fetch tags and branches
    tags=$(get_tags) || { echo "Failed to retrieve tags."; return 1; }
    local_branches=$(get_local_branches) || { echo "Failed to retrieve local branches."; return 1; }

    # Combine tags and branches, only including remotes when requested
    if (( include_remotes )); then
      remote_branches=$(get_remote_branches) || { echo "Failed to retrieve remote branches."; return 1; }
      tags_and_branches=$(printf '%s\n%s\n%s\n' "$local_branches" "$remote_branches" "$tags")
    else
      tags_and_branches=$(printf '%s\n%s\n' "$local_branches" "$tags")
    fi

    # Enhanced preview command with additional context
    local preview_cmd="
        ref=\$(echo {} | awk -F'\t' '{sub(/ +\$/, \"\", \$3); print \$3}');
        if git show-ref --verify --quiet "refs/heads/\$ref" || git show-ref --verify --quiet "refs/remotes/\$ref" || git show-ref --verify --quiet "refs/tags/\$ref"; then
            git log -n 5 --color=always --pretty=format:'%C(yellow)%h %C(cyan)%ar %C(blue)<%an> %C(auto)%d %C(reset)%s' \$ref;
            echo '\n--------STATS-----------';
            git show --color=always --stat \$ref | head -n 5;
            if [ \$(git rev-parse --is-inside-work-tree 2>/dev/null) ]; then
            echo '\n--------DIFF-----------';
                git diff --color=always HEAD...\$ref -- . | head -n 20;
            fi;
        else
            echo 'Reference not found';
        fi"

    # Invoke fzf with improved options
    target=$(
      printf '%s\n' "$tags_and_branches" |
        fzf --height 60% \
            --layout=reverse \
            --border \
            --prompt="Checkout> " \
        --query="$query" \
        --select-1 \
            --info=inline \
            --preview="$preview_cmd" \
            --preview-window=down:40%:wrap \
            --no-hscroll \
            --ansi \
            --delimiter=$'\t' \
            --with-nth=2,3,4,5 \
            --nth=2,3 \
            --tiebreak=index
    ) || return

    # Extract the target branch or tag
    selected=$(echo "$target" | awk -F"\t" '{sub(/ +$/, "", $3); print $3}')

    local worktree_path
    if [[ "${target%%$'\t'*}" == "1" ]]; then
      worktree_path=$(
        git worktree list --porcelain |
          awk -v branch="refs/heads/$selected" '
            /^worktree / { path = substr($0, 10) }
            /^branch / && substr($0, 8) == branch { print path; exit }
          '
      )
    fi

    if [[ -n "$worktree_path" ]]; then
      cd "$worktree_path"
      echo "Switched to worktree '$worktree_path'."
      return
    fi

    # Attempt to checkout the selected branch or tag
    if checkout_ref "$selected"; then
        echo "Checked out '$selected' successfully."
    else
        echo "Failed to checkout '$selected'. Please ensure it exists."
        return 1
    fi
}

# fco_preview - checkout git branch/tag, with a preview showing the commits between the tag/branch and HEAD
fco_preview() {
  local tags branches target
  branches=$(
    git --no-pager branch --all \
      --format="%(if)%(HEAD)%(then)%(else)%(if:equals=HEAD)%(refname:strip=3)%(then)%(else)%1B[0;34;1mbranch%09%1B[m%(refname:short)%(end)%(end)" \
    | sed '/^$/d') || return
  tags=$(
    git --no-pager tag | awk '{print "\x1b[35;1mtag\x1b[m\t" $1}') || return
  target=$(
    (echo "$branches"; echo "$tags") |
    fzf --query "$1" --no-hscroll --no-multi -n 2 \
        --ansi --preview="git --no-pager log -150 --pretty=format:%s '..{2}'") || return
  git checkout $(awk '{print $2}' <<<"$target" )
}

# fwo - switch to a git worktree
fwo() {
  local current target selected

  current=$(git rev-parse --show-toplevel) || return

  target=$(
    git worktree list --porcelain |
      awk -v current="$current" -v home="$HOME" '
        function emit() {
          if (path == "" || bare) return
          label = (path == current) ? "\x1b[32;1mcurrent\x1b[m" : "\x1b[34;1mworktree\x1b[m"
          shown = path
          if (index(shown, home) == 1) shown = "~" substr(shown, length(home) + 1)
          printf "%s\t%s\t%s\t%s\n", path, label, ref, shown
        }
        /^worktree / { emit(); path = substr($0, 10); ref = ""; bare = 0 }
        /^branch / { ref = substr($0, 8); sub("^refs/heads/", "", ref) }
        /^detached$/ { ref = "(detached)" }
        /^bare$/ { bare = 1 }
        END { emit() }
      ' |
      fzf --height 60% \
          --layout=reverse \
          --border \
          --prompt="Worktree> " \
          --query="$1" \
          --select-1 \
          --info=inline \
          --delimiter=$'\t' \
          --with-nth=2,3,4 \
          --preview='git -C {1} log -n 10 --color=always --pretty=format:"%C(yellow)%h %C(cyan)%ar %C(blue)<%an> %C(auto)%d %C(reset)%s"; echo "\n\n--------STATUS-----------"; git -C {1} -c color.status=always status --short' \
          --preview-window=down:40%:wrap \
          --no-hscroll \
          --ansi \
          --tiebreak=index
  ) || return

  selected="${target%%$'\t'*}"
  cd "$selected"
}

# flog - git commit browser
flog() {
  git log --graph --color=always \
      --format="%C(auto)%h%d %s %C(black)%C(bold)%cr" "$@" |
  fzf --query "$1"  --ansi --no-sort --reverse --tiebreak=index --bind=ctrl-s:toggle-sort \
      --bind "ctrl-m:execute:
                (grep -o '[a-f0-9]\{7\}' | head -1 |
                xargs -I % sh -c 'git show --color=always % | less -R') << 'FZF-EOF'
                {}
FZF-EOF"
}

# fcoc - checkout git commit
fcoc() {
  local commits commit
  commits=$(git log --pretty=oneline --abbrev-commit --reverse) &&
  commit=$(echo "$commits" | fzf --query "$1" --tac +s +m -e) &&
  git checkout $(echo "$commit" | sed "s/ .*//")
}

# fcs - get git commit sha
# example usage: git rebase -i `fcs`
fcs() {
  local commits commit
  commits=$(git log --color=always --pretty=oneline --abbrev-commit --reverse) &&
  commit=$(echo "$commits" | fzf --query "$1" --tac +s +m -e --ansi --reverse) &&
  echo -n $(echo "$commit" | sed "s/ .*//")
}

# fstash - easier way to deal with stashes
# type fstash to get a list of your stashes
# enter shows you the contents of the stash
# ctrl-d shows a diff of the stash against your current HEAD
# ctrl-b checks the stash out as a branch, for easier merging
fstash() {
  local out q k sha
  q="$1"
  while out=$(
    git stash list --pretty="%C(yellow)%h %>(14)%Cgreen%cr %C(blue)%gs" |
    fzf --ansi --no-sort --query="$q" --print-query \
        --expect=ctrl-d,ctrl-b);
  do
    # mapfile -t out <<< "$out" # Bash only
    out=("${(f)$(<<< "$out")}") # Zsh alternative
    q="${out[0]}"
    k="${out[1]}"
    sha="${out[-1]}"
    sha="${sha%% *}"
    [[ -z "$sha" ]] && continue
    if [[ "$k" == 'ctrl-d' ]]; then
      git diff $sha
    elif [[ "$k" == 'ctrl-b' ]]; then
      git stash branch "stash-$sha" $sha
      break;
    else
      git stash show -p $sha
    fi
  done
}

# ftags - search ctags
ftags() {
  local line
  [ -e tags ] &&
  line=$(
    awk 'BEGIN { FS="\t" } !/^!/ {print toupper($4)"\t"$1"\t"$2"\t"$3}' tags |
    cut -c1-80 | fzf --query "$1" --nth=1,2
  ) && $EDITOR $(cut -f3 <<< "$line") -c "set nocst" \
                                      -c "silent tag $(cut -f2 <<< "$line")"
}

# Based on: https://gist.github.com/dac09/97b9038e62299eed76ee18a782e3f3b9
