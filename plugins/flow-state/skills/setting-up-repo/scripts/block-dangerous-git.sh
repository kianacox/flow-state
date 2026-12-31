#!/usr/bin/env bash
set -o pipefail

readonly EXIT_ALLOW=0
readonly EXIT_BLOCK=2
readonly FALLBACK_DEFAULT_BRANCHES=(main master)
readonly UNNAMED_BRANCH=HEAD

repo_dir=${CLAUDE_PROJECT_DIR:-.}

decode_json_string() {
  local value=$1 escaped_backslash=$'\x02' character
  value=${value//\\\\/$escaped_backslash}
  while [[ $value =~ \\u00([0-7][0-9a-fA-F]) ]]; do
    printf -v character "\\x${BASH_REMATCH[1]}"
    value=${value%%"${BASH_REMATCH[0]}"*}$character${value#*"${BASH_REMATCH[0]}"}
  done
  value=${value//\\n/$'\n'}
  value=${value//\\r/}
  value=${value//\\t/ }
  value=${value//\\\"/\"}
  value=${value//\\\//\/}
  value=${value//$escaped_backslash/\\}
  printf '%s\n' "$value"
}

read_tool_command() {
  local payload
  payload=$(cat)
  if command -v jq >/dev/null 2>&1; then
    jq -er '.tool_input.command' <<<"$payload" 2>/dev/null
    return
  fi
  local command_field='"command"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)"'
  [[ $payload =~ $command_field ]] && decode_json_string "${BASH_REMATCH[1]}"
}

find_protected_branches() {
  local origin_head
  origin_head=$(git -C "$repo_dir" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
  if [[ -n $origin_head ]]; then
    protected_branches=("${origin_head#origin/}")
  else
    protected_branches=("${FALLBACK_DEFAULT_BRANCHES[@]}")
  fi
}

block() {
  echo "BLOCKED by .claude/hooks/block-dangerous-git.sh: $1. The user has not allowed this. Find a safer way, or ask the user to run it." >&2
  exit "$EXIT_BLOCK"
}

join_continued_lines() {
  local text=$1 carriage_return=$'\r' bash_continuation=$'\\\n' powershell_continuation=$'`\n'
  text=${text//"$carriage_return"/}
  text=${text//"$bash_continuation"/}
  text=${text//"$powershell_continuation"/ }
  printf '%s\n' "$text"
}

remove_redirects() {
  sed -E \
    -e 's/(^|[[:space:]])[0-9&*]+[<>]+&?[[:space:]]*[^][:space:];|&()`<>]*/ /g' \
    -e 's/[<>]+&?[[:space:]]*[^][:space:];|&()`<>]*/ /g'
}

collapse_quoted_phrases() {
  sed -E \
    -e "s/\"([^\"[:space:]]*)\"/\\1/g" \
    -e "s/'([^'[:space:]]*)'/\\1/g" \
    -e "s/\"[^\"]*\"/quoted-phrase/g" \
    -e "s/'[^']*'/quoted-phrase/g"
}

split_into_segments() {
  tr -d "\"'\\\\" | tr '()`' '   ' | tr ';|&' '\n\n\n'
}

every_reading_of() {
  local as_written=$1 joined
  joined=$(join_continued_lines "$as_written")
  {
    printf '%s\n' "$as_written" "$joined"
    printf '%s\n' "$joined" | collapse_quoted_phrases
  } | remove_redirects | split_into_segments
}

can_name_git() {
  local characters_git_can_hide_behind=$'["\'\\\\`\r\n]'
  [[ ${1//$characters_git_can_hide_behind/} == *git* ]]
}

matches_ref_pattern() {
  local ref=$1 pattern=$2
  [[ $ref == $pattern ]]
}

is_protected() {
  local ref=$1 branch
  ref=${ref#refs/}
  ref=${ref#heads/}
  for branch in "${protected_branches[@]}"; do
    matches_ref_pattern "$branch" "$ref" && return 0
    matches_ref_pattern "heads/$branch" "$ref" && return 0
  done
  return 1
}

is_unnamed() {
  [[ -z $1 || $1 == "$UNNAMED_BRANCH" || $1 == @ ]]
}

abbreviates() {
  [[ $1 == --?* && $2 == "$1"* ]]
}

is_short_flag_cluster_with() {
  local word=$1 letter=$2
  [[ $word =~ ^-[a-zA-Z]+$ && $word == *"$letter"* ]]
}

check_reset() {
  local arg
  for arg in "$@"; do
    abbreviates "$arg" --hard && block "git reset --hard discards uncommitted work"
  done
}

check_clean() {
  local arg
  for arg in "$@"; do
    if abbreviates "$arg" --force || is_short_flag_cluster_with "$arg" f; then
      block "git clean with force deletes untracked files"
    fi
  done
}

check_branch() {
  local deletes=false arg
  local -a names=()
  for arg in "$@"; do
    if abbreviates "$arg" --delete || is_short_flag_cluster_with "$arg" d || is_short_flag_cluster_with "$arg" D; then
      deletes=true
    elif [[ $arg != -* ]]; then
      names+=("$arg")
    fi
  done
  [[ $deletes == true ]] || return 0
  local name
  for name in "${names[@]}"; do
    is_protected "$name" && block "deleting the default branch '$name'"
  done
}

check_force_target() {
  is_unnamed "$1" && block "force push that does not name its branch. Name the branch: git push --force-with-lease origin <branch>"
  is_protected "$1" && block "force push to the default branch '$1'"
}

check_push() {
  local forces=false deletes=false pushes_everything=false skip_next=false arg
  local -a positionals=()
  for arg in "$@"; do
    if [[ $skip_next == true ]]; then
      skip_next=false
      continue
    fi
    case $arg in
      --force-if-includes | --no-force*) ;;
      --force-with-lease=*)
        forces=true
        local lease=${arg#--force-with-lease=}
        check_force_target "${lease%%:*}"
        ;;
      --force*) forces=true ;;
      --all | --branches) pushes_everything=true ;;
      -o | --push-option | --repo | --receive-pack | --exec) skip_next=true ;;
      --*)
        abbreviates "$arg" --mirror && block "git push --mirror can overwrite and delete the default branch"
        abbreviates "$arg" --delete && deletes=true
        abbreviates "$arg" --force && forces=true
        ;;
      -*)
        is_short_flag_cluster_with "$arg" f && forces=true
        is_short_flag_cluster_with "$arg" d && deletes=true
        ;;
      *) positionals+=("$arg") ;;
    esac
  done

  if [[ $pushes_everything == true && $forces == true ]]; then
    block "force push of every branch, which includes the default branch"
  fi

  local -a refspecs=("${positionals[@]:1}")
  if [[ ${#refspecs[@]} -eq 0 && $forces == true ]]; then
    check_force_target "$UNNAMED_BRANCH"
  fi

  local refspec destination refspec_forces
  for refspec in "${refspecs[@]}"; do
    refspec_forces=$forces
    if [[ $refspec == +* ]]; then
      refspec_forces=true
      refspec=${refspec#+}
    fi
    destination=${refspec#*:}
    if [[ $deletes == true || $refspec == :?* ]]; then
      is_protected "$destination" && block "deleting the default branch '$destination' on the remote"
    fi
    [[ $refspec_forces == true ]] && check_force_target "$destination"
  done
}

check_git_segment() {
  local -a words=("$@")
  local word
  local index=0 git_index=-1
  for word in "${words[@]}"; do
    if [[ $word == git || $word == */git || $word == git.exe || $word == */git.exe ]]; then
      git_index=$index
      break
    fi
    index=$((index + 1))
  done
  [[ $git_index -ge 0 ]] || return 0

  local position=$((git_index + 1))
  while [[ $position -lt ${#words[@]} ]]; do
    case ${words[$position]} in
      -C | -c | --git-dir | --work-tree | --namespace | --config-env | --attr-source) position=$((position + 2)) ;;
      -*) position=$((position + 1)) ;;
      *) break ;;
    esac
  done
  [[ $position -lt ${#words[@]} ]] || return 0

  local subcommand=${words[$position]}
  local -a arguments=("${words[@]:position+1}")
  case $subcommand in
    reset) check_reset "${arguments[@]}" ;;
    clean) check_clean "${arguments[@]}" ;;
    branch) check_branch "${arguments[@]}" ;;
    push) check_push "${arguments[@]}" ;;
  esac
}

main() {
  local tool_command
  tool_command=$(read_tool_command) || block "the hook could not read the command"
  can_name_git "$tool_command" || exit "$EXIT_ALLOW"

  find_protected_branches

  local segment
  local -a segment_words
  while IFS= read -r segment; do
    read -ra segment_words <<<"$segment"
    [[ ${#segment_words[@]} -gt 0 ]] || continue
    check_git_segment "${segment_words[@]}"
  done < <(every_reading_of "$tool_command" | grep git)

  exit "$EXIT_ALLOW"
}

main
