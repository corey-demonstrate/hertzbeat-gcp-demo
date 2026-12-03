# HertzBeat demo 一鍵部署包

給 Corey：自己跑一台 HertzBeat Manager，監控對外服務 + 憑證到期，告警進 Teams，拿去 demo 給長官看。

## 這個包能 demo 什麼、不能 demo 什麼

**能 demo（公開端點）：**
- icu-vm 兩個 frontend 上線狀態：`pc.medtechdatai.com:9988`、`:2302`（60 秒檢查一次）
- `pc.medtechdatai.com` SSL 憑證剩餘天數（每小時檢查一次）
- 官網上線狀態 + 憑證（等你補 URL，第 4 步）
- 告警觸發 → Webhook → 你已測通的 Power Automate `Test-Teams-Alert` → Teams 收到訊息

**不能 demo（免費 SaaS 也做不到，正式 HertzBeat 才有）：**
內網 7 台 VM、主機 CPU/記憶體/磁碟、Docker 容器、MSSQL/PG、nginx stub_status、告警風暴抑制、ntfy 推播。demo 時先跟長官說清楚這一點：這是「對外服務 + 憑證」的 demo，內網監控要等正式環境建好。

## 需求

- Docker：Windows / Mac 用 Docker Desktop，Linux 用 Docker Engine
- 空閒記憶體 4GB 以上（Manager 最低 4GB，建議 8GB）
- port 1157、1158 沒被佔用
- 電腦能連網（監控對象在外面，憑證要對外握手）
- Mac M1/M2/M3 可用：`apache/hertzbeat:1.9.0` 有 arm64 映像（已查證）

## 版本鎖定（重要）

- 映像全部鎖 **`1.9.0`**。GitHub 雖發了 v1.9.1，但 Docker Hub 至今沒有 1.9.1 的映像（2026-12-03 查證），寫 `:1.9.1` 會 `docker pull` 失敗。部署前可再查一次 Docker Hub 有沒有補上。
- `docker-compose.yml`、`conf/application.yml`、`conf/sureness.yml`、`conf/sql/schema.sql` 都是官方 v1.9.0 原樣（`apache/hertzbeat` 倉庫 `script/docker-compose/hertzbeat-postgresql-victoria-metrics`），只有映像版本是本來就寫 1.9.0，不用改。
- 監控參數對照官方 v1.9.0 的 `app-website.yml`、`app-ssl_cert.yml`（包裡附參考檔），建立監控的 API 格式對照官方 e2e 測試。

## 快速開始（3 步）

### 第 1 步：解壓、填 webhook

把整個資料夾解壓到一個**路徑不含中文與空格**的地方，例如 `C:\hertzbeat-demo` 或 `~/hertzbeat-demo`。

打開 `.env`，先把 `POSTGRES_PASSWORD` 換成你自己的強密碼，再填 `TEAMS_WEBHOOK_URL`（Power Automate `Test-Teams-Alert` 的 HTTP 觸發 URL）。密碼啟用後不要改（改了要重建資料庫，監控設定會清空）。`TEAMS_WEBHOOK_URL` 先留空也可以啟動，告警 demo 前再補。

（如果你已經用上一版的包跑起來了，不要用新版的 `.env` 蓋掉舊的——舊的密碼才是你資料庫的密碼。）

### 第 2 步：啟動

```bash
docker compose up -d
docker compose ps   # 三個容器都要是 running / healthy：postgres、victoria-metrics、hertzbeat
```

第一次啟動要拉映像（Manager 約 577MB、Postgres、VictoriaMetrics），看網速約 2–10 分鐘。起來後開 `http://localhost:1157`，帳號 `admin`、密碼 `hertzbeat`。

**第一次登入立刻改密碼**（右上角頭像 → 帳號設定）。`admin/hertzbeat` 是公開的預設密碼，demo 機不要留著。

### 第 3 步：建立監控（二選一）

**A. 腳本（建議）：**

```bash
# Mac / Linux / Git Bash
bash scripts/setup-monitors.sh

# Windows PowerShell
powershell -ExecutionPolicy Bypass -File scripts\setup-monitors.ps1
```

會建 4 台監控：`icu-frontend-9988`、`icu-frontend-2302`（website，60 秒）、`pc.medtechdatai.com-9988-ssl`、`pc.medtechdatai.com-2302-ssl`（ssl_cert，每小時）。可重複跑，同名會自動跳過。

**B. UI 手動：** 監控 → 新建監控 → 選「網站監測」，填目標 Host `pc.medtechdatai.com`、端口 `9988`、勾 HTTPS；再一台端口 `2302`。憑證監測同理選「SSL 證書監測」，端口分別填 `9988`、`2302`。間隔：網站 60 秒、憑證 3600 秒。

## 第 4 步：補官網 URL（待補）

官網 URL 還沒確認，包裡先留空。拿到後填進 `.env`：

```
OFFICIAL_WEBSITE_HOST=官網 domain（不要加 https://，例如 www.example.com）
OFFICIAL_WEBSITE_PORT=443
OFFICIAL_WEBSITE_SSL=true
```

填好重跑一次第 3 步的腳本，會多建 `official-website` 與 `official-website-ssl`。

## 第 5 步：接 Teams 告警（demo 前必測的一步）

### 5.1 先測 flow 吃不吃新格式

**⚠️ 這是最容易在 demo 當場翻車的地方，先講清楚：**

HertzBeat 1.9.0 的 Webhook 預設送的是 **grouped 格式**（一包裡面有 `status: firing` + `alerts[]` 陣列），而你原本的 `Test-Teams-Alert` flow 是用**舊的單筆格式**（頂層 `alarmId`、`target`、`content`）做的範例 schema。兩種格式長得完全不一樣，flow 的 schema 驗證很可能把新格式擋掉（HTTP 400），Teams 就收不到。

包裡 `payloads/` 有兩個範例，先測就知道：

```bash
bash scripts/test-webhook.sh
```

- 兩個都 202：新舊格式 flow 都吃，直接往下做。
- 新格式 400、舊格式 202：flow 只吃舊格式，照 5.2 改 schema。
- 兩個都 400：先看 Power Automate 執行紀錄的錯誤訊息（通常是 schema 或 flow 被停用）。

### 5.2 若新格式被擋：更新 flow 的 schema（約 2 分鐘）

1. Power Automate → `Test-Teams-Alert` → 觸發器「收到 HTTP 要求時」→「使用範例 JSON 產生結構描述」→ 貼上 `payloads/webhook-new-format.json` 的內容 → 完成。
2. 再把 Teams 那步的訊息內容改成新格式的欄位（Power Automate 運算式寫法）：
   - 告警內容：`triggerBody()?['alerts']?[0]?['content']`
   - 監控對象：`triggerBody()?['alerts']?[0]?['labels']?['instance']`
   - 嚴重度：`triggerBody()?['alerts']?[0]?['labels']?['severity']`
   - 狀態：`triggerBody()?['status']`（`firing` 觸發、`resolved` 恢復）
3. 存檔後重跑 `bash scripts/test-webhook.sh`，新格式要拿到 202，且 Teams 出現測試訊息。

### 5.3 在 HertzBeat 裡建接收者與通知策略（UI，約 5 分鐘）

1. 告警通知 → 新增接收者 → 類型選 **WebHook** → 名稱 `Teams-PowerAutomate` → URL 貼 `Test-Teams-Alert` 的 HTTP 觸發 URL → 確認。
2. 告警通知 → 新增通知策略 → 關聯剛建的接收者 → 通知範圍選這 4 台 demo 監控（或全部監控）→ 確認。
   - 注意：只建接收者不建策略是不會發通知的，兩個都要做。
3. 憑證閾值（告警閾值 → 選 `pc.medtechdatai.com-9988-ssl` 的 `days_remaining` 指標）：
   - `<= 30` warning、`<= 14` critical、`<= 7` critical、`<= 3` critical（跟正式規劃一致）。
   - 網站監測不用另外設閾值：可用性（`available`）本來就有預設告警，下線就會觸發。

## Demo 腳本（給長官看，約 5 分鐘）

1. 開 `http://localhost:1157` 總覽：4 台監控綠燈、兩個 frontend 回應時間。
2. 點進 `pc.medtechdatai.com-9988-ssl`：憑證剩餘天數、到期日（這就是 Let's Encrypt 90 天憑證要解決的問題）。
3. 觸發一次測試告警：監控列表 → 任一 website 監控 → 更多操作 → 停用一次再看 Teams（或直接跑 `test-webhook.sh` 送一筆，Teams 立刻出現測試訊息）。
4. 講三句話收尾：
   - 這是對外服務的 demo，內網 15 台 VM 的監控要等正式 HertzBeat 建好才看得到。
   - 正式環境跑在內網，不靠任何免費 SaaS，監控資料不出公司。
   - 憑證到期提醒在 demo 裡就能看到，這正是當初要解決的 Let's Encrypt 90 天憑證問題。

## 停止 / 清除

```bash
docker compose down      # 停掉容器，資料保留，下次 up -d 繼續用
docker compose down -v   # 連資料一起清掉（監控設定、歷史資料全部重來）
```

## 疑難排解

| 現象 | 處理 |
|---|---|
| `docker compose up -d` 說 port 已被佔用 | `1157` 或 `1158` 被別的程式用了：先停掉那個程式，或改 `.env` 的對應 port（compose 檔裡的 port 對映也要一起改） |
| 容器一直 restarting / 記憶體不足 | 至少留 4GB 空閒記憶體給 Docker Desktop（Docker Desktop → Settings → Resources → Memory 調到 6GB 以上再試） |
| 映像拉不下來 / 卡住 | 換網路重試；`docker compose pull` 看卡在哪一層。映像版本已鎖 1.9.0，不要改成 `latest` 或 `1.9.1` |
| 打不開 `http://localhost:1157` | `docker compose ps` 看 hertzbeat 是不是 healthy；剛啟動要等 1–2 分鐘（等 postgres healthy 才會接著起） |
| 腳本說登入失敗 | 帳號密碼是否被改過（腳本預設 `admin/hertzbeat`）；或 Manager 還沒起來，等 30 秒重跑 |
| 腳本建監控失敗（非 200） | 看報錯的 HTTP code：401 = token 過期，重跑腳本；400 = 參數不合，改走 UI 手動建（第 3 步 B） |
| Teams 沒收到告警 | 先跑 `test-webhook.sh`：400 就是 schema 問題（第 5.2 步）；202 但沒訊息，檢查 flow 的 Teams 那步是不是還在「張貼訊息給自己」（要改成頻道/聊天）以及 flow 是不是開啟狀態 |
| Windows 上腳本跑不起來 | `.sh` 用 Git Bash 跑，不要用 cmd；`.ps1` 用 PowerShell 跑，第一次要加 `-ExecutionPolicy Bypass` |

## 之後接 GCP VM 內部監控（第二階段）

`collectors/collector-gcp-icu.sh` 是 GCP collector 的啟動範本，現在**不用跑**。要跑的前提是 Manager 有公開位址（雲端固定 IP 或 domain）能讓 collector 連回來。demo 跑在筆電 localhost 時 collector 連不回來，等 Manager 位置定案（內網專用 VM 或 Oracle A1）後再用。

## 檔案清單

| 檔案 | 說明 |
|---|---|
| `docker-compose.yml` | 官方 v1.9.0 原樣（Manager + PostgreSQL + VictoriaMetrics） |
| `.env` | 密碼、監聽位址、Teams webhook、官網 URL |
| `conf/application.yml`、`conf/sureness.yml`、`conf/sql/schema.sql` | 官方 v1.9.0 原樣，compose 掛載用 |
| `app-website.yml`、`app-ssl_cert.yml` | 參考：官方 v1.9.0 監控參數定義 |
| `scripts/setup-monitors.sh`、`.ps1` | 建 4 台 demo 監控 |
| `scripts/test-webhook.sh` | 測 flow 吃不吃新/舊 webhook 格式 |
| `payloads/webhook-new-format.json` | 1.9.0 預設 grouped 格式範例（更新 flow schema 用） |
| `payloads/webhook-old-format.json` | 舊單筆格式範例（原本 flow 用的格式） |
| `collectors/collector-gcp-icu.sh` | 第二階段 GCP collector 範本（現在不用跑） |

## 上傳 GitHub，用 codebase demo

### 可以，但先確認三件事

1. **建議用 private repo。** 包裡有你們內網的機器名稱（icu-vm、h365-ap 等）與對外 hostname，雖然都不是密碼，但沒必要公開。公司帳號的話也先確認一下公司對 GitHub repo 的規定。
2. **`.env` 不會進去。** `.gitignore` 已擋掉 `.env`、`dbdata/`、`logs/`、`ext-lib/`。上傳前跑 `git status` 確認：應該只看到 `.env.example`，看不到 `.env`。如果你在本機已經用上一版的包跑起來了，**絕對不要把舊的 `.env` 貼上 GitHub**——舊包的 `.env` 有一組真密碼，只留在你本機就好。
3. **`conf/sureness.yml` 用的是官方預設的 JWT/AES secret（公開的，每個人從官方 repo 抓都是同一組）。** demo 可以用，正式環境一定要換掉；`conf/application.yml` 裡的 `YOUR_API_KEY_HERE` 類佔位符是空的，不用理。

### 從 repo demo 的流程

```bash
git clone <你的 repo>
cd <repo>
cp .env.example .env     # 再把 POSTGRES_PASSWORD、TEAMS_WEBHOOK_URL 填上
docker compose up -d
bash scripts/setup-monitors.sh   # Windows 用 setup-monitors.ps1
```

跟本機跑是同一套，只是程式碼放 GitHub 上，任何一台有 Docker 的機器 clone 下來就能跑。

### Codespaces demo（不用自己裝 Docker，但有坑）

包裡已附 `.devcontainer/devcontainer.json`（docker-in-docker、轉發 1157、起來後自動 `docker compose up -d`），開法：repo 頁 → Code → Codespaces → Create codespace on main。

- 免費額度（個人帳號）：每月 120 core-hours，2-core 機器約 60 小時；公司 org 帳號可能要付費，開之前看一下帳單設定。額度以 GitHub 官方頁面為準。
- 開起來後，到 Ports 面板把 1157 設成 **Public**，再把轉發網址（`https://<codespace>-1157.app.github.dev`）貼給長官開；預設是 Private，別人打不開。
- Codespace 閒置預設 30 分鐘會自動停，demo 前把閒置逾時調高（最多 4 小時），或 demo 時保持操作。
- **這條路徑未實測**：draconia 這邊開不了 Codespaces，`devcontainer.json` 是按官方文件寫的，第一次用若起不來，把報錯貼回來。

#### Codespaces 連不上：`Failed to connect to relay url Code: 1006`

這是 VS Code 網頁版連不上 codespace 的 relay（WebSocket 異常斷線），是 Codespaces 常見的老問題，不是這個包的問題。GitHub 官方狀態頁目前顯示 Codespaces 運作正常（2026-12-03 查），所以先從你這邊排查，照順序試：

1. 按畫面上的 **Retry connecting to the codespace**（有時只是短暫抖動）。
2. 改用 **VS Code 桌面版**開（裝 GitHub Codespaces 擴充套件，從桌面版連——回報裡桌面版常在瀏覽器失敗時照常連得上）。
3. 用**無痕視窗**開（排除瀏覽器擴充套件擋掉連線）。
4. 改用**手機熱點**開（排除公司防火牆／proxy——這一步最能定性：熱點能連，就是公司網路擋了 relay 的 WebSocket `wss://*.rel.tunnels.api.visualstudio.com`；熱點也不能連，就是瀏覽器或 GitHub 那邊的問題）。
5. 還是不行就把這個 codespace **刪掉重建**（回報裡壞掉的 codespace 常常救不回來，重建最快；注意：刪之前先確認改過的檔案都已 push，沒 push 的會跟著消失）。
6. 上 [githubstatus.com](https://www.githubstatus.com) 看 Codespaces 有沒有事故。

如果確定是公司防火牆擋：要請 MIS 放行 `*.github.dev` 與 `*.rel.tunnels.api.visualstudio.com`，或改用 VS Code 桌面版／`gh codespace ssh` 繞過。趕時間的話直接放棄 Codespaces，demo 跑在本機最穩。

---
製作：draconia，2026-12-03。版本：HertzBeat 1.9.0（Docker Hub 無 1.9.1 映像，部署前可再查）。未在實際環境跑過，第一次啟動若遇到問題，把報錯貼回來我幫你看。
