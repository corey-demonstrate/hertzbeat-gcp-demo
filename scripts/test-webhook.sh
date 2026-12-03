#!/usr/bin/env bash
# 測 Power Automate Test-Teams-Alert 流程吃不吃 HertzBeat 1.9.0 的 webhook
# 用法：先把 .env 的 TEAMS_WEBHOOK_URL 填好，再跑 bash scripts/test-webhook.sh
# 會先送新格式（1.9.0 預設的 grouped 格式），再送舊格式（你原本 flow 用的單筆格式）。
set -u
cd "$(dirname "$0")/.." || exit 1
if [ -f .env ]; then set -a; . ./.env; set +a; fi
URL="${TEAMS_WEBHOOK_URL:-}"
if [ -z "$URL" ]; then echo "TEAMS_WEBHOOK_URL 是空的：先把 .env 填上 Test-Teams-Alert 的 HTTP 觸發 URL 再跑。"; exit 1; fi
echo "== 新格式（1.9.0 預設 grouped 格式）=="
code=$(curl -s -o /tmp/hb-hook-new.out -w "%{http_code}" -X POST "$URL" -H 'Content-Type: application/json' --data-binary @payloads/webhook-new-format.json)
echo "HTTP $code"; head -c 300 /tmp/hb-hook-new.out; echo
echo "== 舊格式（原本 flow 的單筆格式）=="
code=$(curl -s -o /tmp/hb-hook-old.out -w "%{http_code}" -X POST "$URL" -H 'Content-Type: application/json' --data-binary @payloads/webhook-old-format.json)
echo "HTTP $code"; head -c 300 /tmp/hb-hook-old.out; echo
echo "判讀：202 = flow 收到了，去 Teams 看訊息有沒有出現；400 = flow 的 JSON schema 不合該格式（看 README 第 5 步，用 payloads/webhook-new-format.json 重新產生 schema）。"
