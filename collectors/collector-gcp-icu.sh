#!/usr/bin/env bash
# ⚠️ 第二階段才用，demo 現在不用跑這支。
# 這是 GCP 專案裡的 collector 範本：跑在 icu-vm 的 Docker 上，以 private 模式連回 Manager，
# 之後才能監控 GCP VM 內部（SSH 主機指標、Docker、MSSQL/PG）。
# 前提：Manager 必須有一個公開位址（雲端 VM 的固定 IP 或 domain）填進 MANAGER_HOST。
# 你現在的 demo Manager 若跑在自己筆電 localhost，collector 連不回來，所以這支先放著。
set -u
MANAGER_HOST="${MANAGER_HOST:-<內網 Manager 對外 IP 或 domain，5 台 collector 填同一個值>}"
docker run -d \
  -e IDENTITY=collector-gcp-icu \
  -e MODE=private \
  -e MANAGER_HOST="$MANAGER_HOST" \
  -e MANAGER_PORT=1158 \
  --network host \
  --restart=always \
  --name hertzbeat-collector \
  apache/hertzbeat-collector:1.9.0
# --network host 的原因：collector 在容器裡，容器內的 localhost 不是宿主機；
# icu-vm 要監控本機 Docker（2375）時，一定要 host 網路或填宿主機真實內網 IP。
# 其餘 4 台只要改 IDENTITY 與 --name：
#   collector-gcp-h365（h365-ap）、collector-gcp-vghtpe（pcc-vm）、
#   collector-gcp-wmt（official-website）、collector-gcp-pcc-vghtpe（pcc-ap）
# 映像版本鎖 1.9.0：Docker Hub 尚無 1.9.1 tag（2026-12-03 查證），寫 1.9.1 會 pull 失敗。
