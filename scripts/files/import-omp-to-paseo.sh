#!/bin/zsh

# import-omp-to-paseo - import recent omp sessions Paseo does not have yet as Paseo agents
#
#   import-omp-to-paseo         import sessions active in the last 30 days, oldest first
#   import-omp-to-paseo -d N    only sessions active in the last N days; -d 0 imports every session
#   import-omp-to-paseo -n      dry run: list what would be imported
#   import-omp-to-paseo -b N    restart the Paseo worker after every N imports (default 10)
#
# a session's last activity is when its last message was sent (message.timestamp). neither file
# mtime nor the entry timestamp works: resuming a session, which importing does, appends an exit
# entry, plus a synthetic aborted reply if the last turn never finished, both stamped with now.
#
# Paseo has a session when any agent record under $PASEO_HOME/agents (archived ones included)
# holds it as its current or a previous omp session, by id or by file.
#
# skipped: subagent transcripts (nested under their parent session's dir), sessions without a
# user message (drafts), and sessions whose cwd is gone (Paseo refuses them). sessions open in a
# running omp are imported too; Paseo's resume of one appends to the same file the live omp writes.
#
# every import leaves a ~150MB `omp --mode rpc-ui` runtime alive in the Paseo daemon, so the
# worker is restarted every -b imports and once at the end; imported agents reload lazily when
# opened. a restart first waits for running Paseo agents to finish, since it would interrupt them.

usage() { echo "usage: import-omp-to-paseo [-n] [-d days] [-b batch]" >&2; exit 2; }

dry_run=0
days=30
batch=10
while getopts nd:b: opt; do
  case $opt in
    n) dry_run=1 ;;
    d) days=$OPTARG ;;
    b) batch=$OPTARG ;;
    *) usage ;;
  esac
done
shift $(( OPTIND - 1 ))
(( $# == 0 )) || usage
[[ "$days" == <0-> && "$batch" == <1-> ]] || usage

zmodload zsh/datetime
cutoff_ms=$(( (EPOCHSECONDS - days * 86400) * 1000 ))

sessions_dir="${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}/sessions"
agents_dir="${PASEO_HOME:-$HOME/.paseo}/agents"

if (( ! dry_run )); then
  omp_provider=$(paseo provider ls --json 2>/dev/null |
    jq -r '.[] | select(.provider == "omp") | "\(.enabled) \(.status)"')
  if [[ "$omp_provider" != "Enabled available" ]]; then
    echo "Paseo's omp provider is not ready (${omp_provider:-daemon unreachable})." >&2
    echo "Enable Oh My Pi in Paseo (agents.providers.omp.enabled in ~/.paseo/config.json), then run \`paseo reload\`." >&2
    exit 1
  fi
fi

typeset -A in_paseo
local key file
if [[ -d "$agents_dir" ]]; then
  for key in "${(@f)$(find "$agents_dir" -name '*.json' -exec jq -r '
      .persistence, (.previousSessions // [])[]
      | select(.provider? == "omp")
      | .sessionId, (.nativeHandle // empty)' {} + 2>/dev/null)}"; do
    [[ -n "$key" ]] && in_paseo[$key]=1
  done
fi

err_file=$(mktemp)
trap 'rm -f "$err_file"' EXIT

local -i pending=0 imported=0 already=0 failed=0 skipped=0

restart_worker() {
  local running announced=0
  while running=$(paseo ls -a --json 2>/dev/null | jq '[.[] | select(.status == "running")] | length') &&
    (( running > 0 )); do
    (( announced++ )) || echo "waiting for $running running Paseo agent(s) to finish before restarting the worker"
    sleep 15
  done
  if ! paseo restart >/dev/null 2>&1; then
    echo "paseo restart failed; imported runtimes stay loaded until the worker restarts" >&2
    exit 1
  fi
  pending=0
}

local info id cwd out last_message
local -a files
# oldest first, so the newest chats are also the newest Paseo agents. a file untouched for N days
# has no message newer than that, so the mtime glob is a cheap first cut
if (( days )); then
  files=("$sessions_dir"/*/*.jsonl(N.Omm-$days))
else
  files=("$sessions_dir"/*/*.jsonl(N.Om))
fi
for file in "${files[@]}"; do
  if (( days )); then
    # the tail can start mid-line, hence fromjson?
    last_message=$(tail -c 262144 "$file" |
      jq -R -r 'fromjson? | select(.type == "message") | .message.timestamp // empty' | tail -n 1)
    [[ -n "$last_message" ]] && (( last_message < cutoff_ms )) && continue
  fi

  info=$(jq -n -r '
    first(inputs | select(.type == "session")) as $header
    | first(inputs | select(.type == "message" and .message.role == "user"))
    | [$header.id, $header.cwd] | @tsv' "$file" 2>/dev/null)
  [[ -n "$info" ]] || continue
  id=${info%%$'\t'*}
  cwd=${info#*$'\t'}

  if [[ -n "$in_paseo[$id]" || -n "$in_paseo[$file]" ]]; then
    (( already++ ))
    continue
  fi
  if [[ ! -d "$cwd" ]]; then
    echo "skip $id: cwd $cwd no longer exists"
    (( skipped++ ))
    continue
  fi

  if (( dry_run )); then
    echo "would import $id ($cwd)"
    (( imported++ ))
    continue
  fi

  if out=$(paseo import --provider omp --cwd "$cwd" --json "$file" 2>"$err_file"); then
    echo "imported $id ($cwd): $(jq -r '.title // "-"' <<<"$out")"
    (( imported++, pending++ ))
    (( pending >= batch )) && restart_worker
  else
    echo "failed $id ($cwd): $(sed -n '/^{/,$p' "$err_file" | jq -r '.error.message // empty' 2>/dev/null)" >&2
    (( failed++ ))
  fi
done

(( pending > 0 )) && restart_worker

if (( days )); then
  window="sessions active in the last $days days"
else
  window="all sessions"
fi
if (( dry_run )); then
  echo "$window: $imported to import, $already already in Paseo, $skipped skipped"
else
  echo "$window: $imported imported, $already already in Paseo, $skipped skipped, $failed failed"
fi
(( failed == 0 ))
