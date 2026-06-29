#!/usr/bin/env bash
# AI usage tracker — logs sessions to ~/.ai_usage.csv
# Usage:
#   ai_usage log   — record a new session interactively
#   ai_usage add   [model] [input_tokens] [output_tokens] [task]  — non-interactive
#   ai_usage summary  — show totals by model + estimated cost
#   ai_usage recent   — show last 20 entries

set -euo pipefail

LOG_FILE="${AI_USAGE_FILE:-$HOME/.ai_usage.csv}"

# Approximate prices per 1M tokens (update as needed)
declare -A INPUT_PRICE=(
  ["claude-opus-4"]="15.00"
  ["claude-sonnet-4"]="3.00"
  ["claude-haiku-4"]="0.80"
  ["gpt-4o"]="5.00"
  ["gpt-4o-mini"]="0.15"
  ["gemini-1.5-pro"]="3.50"
  ["gemini-1.5-flash"]="0.35"
  ["default"]="3.00"
)
declare -A OUTPUT_PRICE=(
  ["claude-opus-4"]="75.00"
  ["claude-sonnet-4"]="15.00"
  ["claude-haiku-4"]="4.00"
  ["gpt-4o"]="15.00"
  ["gpt-4o-mini"]="0.60"
  ["gemini-1.5-pro"]="10.50"
  ["gemini-1.5-flash"]="1.05"
  ["default"]="15.00"
)

ensure_header() {
  if [[ ! -f "$LOG_FILE" ]]; then
    echo "timestamp,model,input_tokens,output_tokens,cost_usd,task" > "$LOG_FILE"
  fi
}

cost_for() {
  local model="$1" in_tok="$2" out_tok="$3"
  local ip="${INPUT_PRICE[$model]:-${INPUT_PRICE[default]}}"
  local op="${OUTPUT_PRICE[$model]:-${OUTPUT_PRICE[default]}}"
  awk "BEGIN { printf \"%.6f\", ($in_tok * $ip / 1000000) + ($out_tok * $op / 1000000) }"
}

cmd_log() {
  ensure_header
  echo "--- Log AI session ---"
  read -rp "Model (e.g. claude-sonnet-4): " model
  read -rp "Input tokens:  " input_tokens
  read -rp "Output tokens: " output_tokens
  read -rp "Task (one-line description): " task

  local ts cost
  ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  cost=$(cost_for "$model" "$input_tokens" "$output_tokens")
  # Escape any commas in task description
  task="${task//,/;}"
  echo "$ts,$model,$input_tokens,$output_tokens,$cost,$task" >> "$LOG_FILE"
  echo "Logged. Cost: \$$cost"
}

cmd_add() {
  ensure_header
  local model="${1:?model required}" \
        in_tok="${2:?input_tokens required}" \
        out_tok="${3:?output_tokens required}" \
        task="${4:-unspecified}"
  local ts cost
  ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  cost=$(cost_for "$model" "$in_tok" "$out_tok")
  task="${task//,/;}"
  echo "$ts,$model,$in_tok,$out_tok,$cost,$task" >> "$LOG_FILE"
  echo "Logged. Cost: \$$cost"
}

cmd_summary() {
  ensure_header
  echo ""
  echo "=== AI Usage Summary ==="
  echo ""
  # Skip header, aggregate by model
  awk -F',' '
    NR == 1 { next }
    {
      model = $2
      in_tok[model]  += $3
      out_tok[model] += $4
      cost[model]    += $5
      count[model]   += 1
    }
    END {
      total_cost = 0
      printf "%-22s %8s %10s %10s %10s %8s\n",
             "Model", "Sessions", "Input(k)", "Output(k)", "Cost(USD)", "Avg$/sess"
      print  "----------------------------------------------------------------------"
      for (m in model) {}
      for (m in count) {
        avg = cost[m] / count[m]
        printf "%-22s %8d %10.1f %10.1f %10.4f %9.4f\n",
               m, count[m], in_tok[m]/1000, out_tok[m]/1000, cost[m], avg
        total_cost += cost[m]
      }
      print  "----------------------------------------------------------------------"
      printf "%-22s %8s %10s %10s %10.4f\n", "TOTAL", "", "", "", total_cost
    }
  ' "$LOG_FILE"
  echo ""
}

cmd_recent() {
  ensure_header
  echo ""
  echo "=== Last 20 Sessions ==="
  echo ""
  { head -1 "$LOG_FILE"; tail -n +2 "$LOG_FILE" | tail -20; } \
    | awk -F',' '{
        printf "%-22s %-20s %8s %8s %9s  %s\n",
               $1, $2, $3, $4, "$"$5, $6
      }'
  echo ""
}

cmd="${1:-help}"
shift || true

case "$cmd" in
  log)     cmd_log ;;
  add)     cmd_add "$@" ;;
  summary) cmd_summary ;;
  recent)  cmd_recent ;;
  *)
    echo "Usage: ai_usage <log|add|summary|recent>"
    echo ""
    echo "  log                                     — interactive session entry"
    echo "  add <model> <in_tok> <out_tok> <task>   — non-interactive entry"
    echo "  summary                                 — totals by model with cost"
    echo "  recent                                  — last 20 entries"
    echo ""
    echo "Log file: \$AI_USAGE_FILE (default: ~/.ai_usage.csv)"
    ;;
esac
