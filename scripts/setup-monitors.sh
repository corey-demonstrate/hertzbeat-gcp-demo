#!/usr/bin/env bash
# HertzBeat demo 監控建立腳本（bash + curl + python3）
# 用法：先 docker compose up -d，等 Manager 起來，再跑：
#   bash scripts/setup-monitors.sh
# 會建 4 台監控：website x2（:9988、:2302，60 秒）+ ssl_cert x2（:9988、:2302，3600 秒）。
# .env 裡 OFFICIAL_WEBSITE_HOST 有填的話，會再多建官網 website + ssl_cert 各 1 台。
# 可重複跑：已存在的同名監控會自動跳過。
# 需求：curl、python3。Windows 請用 Git Bash 跑；沒 python3 會提示改走 README 的 UI 步驟。
set -u
cd "$(dirname "$0")/.." || exit 1

BASE="${HERTZBEAT_URL:-http://localhost:1157}"
USER="${HERTZBEAT_USER:-admin}"
PASS="${HERTZBEAT_PASS:-hertzbeat}"

if [ -f .env ]; then
  # shellcheck disable=SC1091
  set -a; . ./.env; set +a
fi
OFFICIAL_HOST="${OFFICIAL_WEBSITE_HOST:-}"
OFFICIAL_PORT="${OFFICIAL_WEBSITE_PORT:-443}"
OFFICIAL_SSL="${OFFICIAL_WEBSITE_SSL:-true}"

command -v curl >/dev/null 2>&1 || { echo "找不到 curl，請先安裝 curl，或改走 README 的 UI 步驟。"; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "找不到 python3，請先安裝 python3，或改走 README 的 UI 步驟。"; exit 1; }

echo "登入 $BASE ..."
TOKEN=$(curl -s -X POST "$BASE/api/account/auth/form" \
  -H 'Content-Type: application/json' \
  -d "{\"identifier\":\"$USER\",\"credential\":\"$PASS\"}" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('data',{}).get('token',''))")
if [ -z "$TOKEN" ]; then
  echo "登入失敗：帳號密碼不對，或 Manager 還沒起來（先確認 docker compose ps 三個容器都是 healthy / running，再等 30 秒重跑）。"
  exit 1
fi
echo "登入成功。"

EXISTING=$(curl -s "$BASE/api/monitors?pageIndex=0&pageSize=200" -H "Authorization: Bearer $TOKEN" \
  | python3 -c "import json,sys; d=json.load(sys.stdin); print(' '.join(str(m.get('name','')) for m in d.get('data',{}).get('content',[]))) " 2>/dev/null || echo "")

# 建 JSON payload（欄位與型別對照官方 v1.9.0 app-website.yml / app-ssl_cert.yml 與 e2e 測試）
# type 代碼：0=數字、1=字串/布林；value 與 paramValue 兩種鍵都帶，後端兩個版本格式都吃得到。
build_payload() { # name app host port ssl intervals
  python3 - "$1" "$2" "$3" "$4" "$5" "$6" <<'EOF'
import json, sys
name, app, host, port, ssl, intervals = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), sys.argv[5] == "true", int(sys.argv[6])
def p(field, t, value=None):
    d = {"field": field, "type": t}
    if value is not None:
        d["value"] = value
        d["paramValue"] = value
    return d
if app == "website":
    params = [p("host", 1, host), p("port", 0, port), p("uri", 1),
              p("ssl", 1, ssl), p("timeout", 0), p("authType", 1),
              p("username", 1), p("password", 1), p("keyword", 1)]
else:
    params = [p("host", 1, host), p("port", 0, port), p("uri", 1)]
print(json.dumps({"detected": False, "collector": "",
                  "monitor": {"name": name, "app": app, "host": host,
                              "intervals": intervals, "status": 1, "tags": []},
                  "params": params}))
EOF
}

create_monitor() { # name app host port ssl intervals
  local name="$1"
  case " $EXISTING " in
    *" $name "*) echo "跳過：$name 已存在"; return 0;;
  esac
  local tmp; tmp=$(mktemp)
  build_payload "$@" > "$tmp"
  local code; code=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/monitor" \
    -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' --data-binary @"$tmp")
  rm -f "$tmp"
  if [ "$code" = "200" ]; then echo "已建立：$name"; else echo "失敗：$name（HTTP $code，請看 README 疑難排解）"; fi
}

create_monitor "icu-frontend-9988"      website  pc.medtechdatai.com 9988 true  60
create_monitor "icu-frontend-2302"      website  pc.medtechdatai.com 2302 true  60
create_monitor "pc.medtechdatai.com-9988-ssl" ssl_cert pc.medtechdatai.com 9988 true 3600
create_monitor "pc.medtechdatai.com-2302-ssl" ssl_cert pc.medtechdatai.com 2302 true 3600

if [ -n "$OFFICIAL_HOST" ]; then
  create_monitor "official-website" website "$OFFICIAL_HOST" "$OFFICIAL_PORT" "$OFFICIAL_SSL" 60
  create_monitor "official-website-ssl" ssl_cert "$OFFICIAL_HOST" "$OFFICIAL_PORT" "$OFFICIAL_SSL" 3600
else
  echo "提醒：.env 的 OFFICIAL_WEBSITE_HOST 是空的，官網監控沒建（README 第 4 步）。先補 URL 再重跑這支腳本即可。"
fi

echo "完成。打開 $BASE 看監控列表（帳號 admin，第一次登入請先改密碼）。"
