#!/bin/bash
# t3-flow: start one worker thread for one ticket and wait for it.
# Run this with Claude Code's run_in_background; it exits when the worker's turn ends.
#
# usage: run-worker.sh <repo> <dossier> <NN> <provider> <model> <base-branch> <worker-branch> [effort]
#   provider: claude_qwen4 (local Qwen4) or claudeAgent (Claude subscription)
#   effort:   only for claudeAgent, passed as --option effort=<effort>
# reads:  <dossier>/prompts/<NN>.md          the full worker prompt (ticket text included)
# writes: <dossier>/workers/<NN>.thread.json thread id, worktree, branch, HEAD check (written within ~30 s)
#         <dossier>/workers/<NN>.result.json t3's --wait --json output (status, reply, output)
#         <dossier>/workers/<NN>.exit        t3's exit code: 0 turn ended, 1 run failed, 2 waiting for an answer
#         <dossier>/workers/<NN>.ollama      local-model request count before and after
# exit code: same as t3's, or 64 on bad arguments.
set -u
[ $# -ge 7 ] || { echo "usage: $0 <repo> <dossier> <NN> <provider> <model> <base-branch> <worker-branch> [effort]" >&2; exit 64; }
REPO=$1; DOSSIER=$2; NN=$3; PROVIDER=$4; MODEL=$5; BASE=$6; BRANCH=$7; EFFORT=${8:-}
T3=${T3:-$(command -v t3 || echo "$HOME/.t3/bin/t3")}
SCHEMA="$(cd "$(dirname "$0")/.." && pwd)/references/worker-result.schema.json"
PROMPT="$DOSSIER/prompts/$NN.md"
OUT="$DOSSIER/workers"; mkdir -p "$OUT"
[ -f "$PROMPT" ] || { echo "missing prompt $PROMPT" >&2; exit 64; }
TITLE="t3-flow $(basename "$DOSSIER") $NN"
OLLAMA_LOG="$HOME/.ollama/logs/server.log"
count_ollama() { [ -f "$OLLAMA_LOG" ] && grep -c "/v1/messages" "$OLLAMA_LOG" || echo 0; }

cd "$REPO" || exit 64
BASE_TIP=$(git rev-parse "$BASE") || exit 64
BEFORE=$(count_ollama)

# Side job: as soon as the thread exists, record where it runs and check its HEAD started at the base tip.
(
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    sleep 3
    ID=$("$T3" thread list --project "$REPO" --json 2>/dev/null | TITLE="$TITLE" python3 -c '
import json,os,sys
for t in json.load(sys.stdin):
    if t.get("title") == os.environ["TITLE"]:
        print(t["threadId"]); break')
    [ -n "$ID" ] || continue
    "$T3" thread show --json "$ID" 2>/dev/null | BASE_TIP="$BASE_TIP" REPO="$REPO" BRANCH="$BRANCH" python3 -c '
import json,os,subprocess,sys
t = json.load(sys.stdin)["thread"]
wt = t.get("worktreePath")
if not wt: sys.exit(1)
base = subprocess.run(["git","-C",os.environ["REPO"],"merge-base",os.environ["BASE_TIP"],os.environ["BRANCH"]],capture_output=True,text=True).stdout.strip()
print(json.dumps({"threadId": t["threadId"], "link": t.get("link"), "providerInstanceId": t.get("providerInstanceId"),
  "model": t.get("model"), "runtimeMode": t.get("runtimeMode"), "worktreePath": wt, "branch": t.get("branch"),
  "base_tip": os.environ["BASE_TIP"], "ticket_base": base, "head_ok": base == os.environ["BASE_TIP"]}, indent=1))' > "$OUT/$NN.thread.json" && break
  done
) &

ARGS=(thread start --provider "$PROVIDER" --model "$MODEL" --worktree "$BASE" --branch "$BRANCH" --title "$TITLE" --output-schema "$SCHEMA" --wait --json)
[ -n "$EFFORT" ] && ARGS+=(--option "effort=$EFFORT")
"$T3" "${ARGS[@]}" "$REPO" - < "$PROMPT" > "$OUT/$NN.result.json" 2> "$OUT/$NN.err"
CODE=$?
echo "$CODE" > "$OUT/$NN.exit"
wait
echo "before=$BEFORE after=$(count_ollama)" > "$OUT/$NN.ollama"
echo "worker $NN: t3 exit $CODE; see $OUT/$NN.result.json and $OUT/$NN.thread.json"
exit $CODE
