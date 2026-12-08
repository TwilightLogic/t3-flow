#!/bin/bash
# t3-flow: send a rework message to a ticket's existing worker thread and wait for it.
# Run this with Claude Code's run_in_background.
#
# usage: rework-worker.sh <dossier> <NN> <round>
# reads:  <dossier>/workers/<NN>.thread.json          for the thread id
#         <dossier>/prompts/<NN>.rework<round>.md     the rework message (what failed, with evidence)
# writes: <dossier>/workers/<NN>.rework<round>.json   t3's --wait --json output
#         <dossier>/workers/<NN>.rework<round>.exit   t3's exit code
set -u
[ $# -eq 3 ] || { echo "usage: $0 <dossier> <NN> <round>" >&2; exit 64; }
DOSSIER=$1; NN=$2; ROUND=$3
T3=${T3:-$(command -v t3 || echo "$HOME/.t3/bin/t3")}
SCHEMA="$(cd "$(dirname "$0")/.." && pwd)/references/worker-result.schema.json"
OUT="$DOSSIER/workers"
MSG="$DOSSIER/prompts/$NN.rework$ROUND.md"
[ -f "$MSG" ] || { echo "missing $MSG" >&2; exit 64; }
ID=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["threadId"])' "$OUT/$NN.thread.json") || exit 64
"$T3" thread send --output-schema "$SCHEMA" --wait --json "$ID" - < "$MSG" > "$OUT/$NN.rework$ROUND.json" 2> "$OUT/$NN.rework$ROUND.err"
CODE=$?
echo "$CODE" > "$OUT/$NN.rework$ROUND.exit"
echo "worker $NN rework $ROUND: t3 exit $CODE; see $OUT/$NN.rework$ROUND.json"
exit $CODE
