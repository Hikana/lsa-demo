# 講師示範：選課系統的 3 秒之謎

5–10 分鐘的台上示範。讓學生看到：

- **metrics** 只看得出「加選變慢了」，按課程、按結果分開看都找不到原因。
- **trace** 找得出原因：只有「已選很多門課」的同學才慢。
- 再用 **trace ID** 找到同一筆請求的 **log**。三種資料靠同一個編號串起來，這就是 o11y。

學生不用跑，只看講師螢幕。

## 故事（講師心裡知道，先別說）

加選時，大部分同學約 0.2 秒，有一部分同學要等約 3 秒。
原因在「檢查衝堂」這一步：要跟已選的每一門課比對，**已選 20 門以上**的同學會慢到約 3 秒。
metrics 的標籤只有「課程」和「結果」，沒有「已選幾門」，所以光看 metrics 找不到。

## 架構

| 容器 | 做什麼 |
|---|---|
| `lgtm` | `grafana/otel-lgtm:0.42.0`，一個容器包含 Grafana、Prometheus（metrics）、Tempo（traces）、Loki（logs） |
| `enroll` | 加選服務（`app/app.py`）。每次加選分三個 span：查課程 → 檢查衝堂 → 寫入 |
| `loadgen` | 每秒 5 個加選請求。啟動 30 秒後，已選 20–30 門的同學（佔 10%）才加入 |

只有 Grafana 對外，而且只綁 `127.0.0.1:3000`。

## 事前準備（Ubuntu 24.04，只要做一次）

```bash
sudo apt update
```
```bash
sudo apt install -y docker.io docker-compose-v2 git
```
```bash
sudo usermod -aG docker $USER
```
做完登出再登入，`docker` 才不用加 `sudo`。

## 啟動

```bash
git clone https://github.com/Hikana/lsa-demo.git
```
```bash
cd lsa-demo/demo/slow-enroll
```
```bash
docker compose up -d --build
```

第一次要下載映像檔（lgtm 約 1 GB），大概 2–3 分鐘。**上課前一天先跑一次**，映像檔就會留在機器上。

從講師筆電連到 VM 的 Grafana（`<VM_IP>` 換成 VM 的 IP）：
```bash
ssh -L 3000:localhost:3000 student@<VM_IP>
```
瀏覽器開 **http://localhost:3000**，不用登入。

**啟動 2 分鐘後**再開始示範：前 30 秒只有一般同學，之後慢的同學才加入，圖表上才看得到「變慢了」。

## 示範步驟

### 1. 看 metrics：變慢了，但看不出原因（約 2 分鐘）

左側 **Dashboards** → **選課系統：加選耗時**。

- **上面那張**：p50 一直在 0.2 秒左右，**p99 在某個時間點跳到 3 秒**。（p99 = 最慢的那 1% 的人要等多久）
  > 台詞：「大部分人很快，但最慢的那群人要等 3 秒。是哪門課的問題嗎？」
- **左下「按課程分開」**：5 門課的 p99 全都在 3 秒，一樣高。
  > 「每門課都一樣慢，不是某門課的問題。那是加選失敗的人比較慢嗎？」
- **右下「按結果分開」**：成功、額滿、衝堂也都一樣高。
  > 「也不是。metrics 只能照我們**事先準備好的標籤**分組，準備的標籤裡沒有答案，就查不下去了。」

### 2. 看 trace：找出慢在哪一步（約 2 分鐘）

左側 **Explore** → 上方資料來源選 **Tempo** → 查詢類型選 **TraceQL**，輸入：

```
{ duration > 2s }
```

按右上角 **Run query**，點任何一筆 trace。

- 瀑布圖上，**「檢查衝堂」佔了將近 3 秒**，其他兩步都很短。
  > 「問題在檢查衝堂。可是為什麼只有某些人慢？」
- 點開 `POST /enroll` 這個 span，看 **Attributes**：`student.enrolled_count` 是 **20 以上**，例如 25。

### 3. 多看幾筆：慢的都是「已選很多門」的同學（約 1 分鐘）

回到搜尋結果，再點兩、三筆，每一筆的 `student.enrolled_count` 都是 20 以上。

想一次證明給學生看，可以換成這個查詢：

```
{ span.student.enrolled_count < 20 && duration > 2s }
```

結果是**空的**：已選不到 20 門的同學，沒有一個超過 2 秒。

> 「原因找到了：已選很多門課的同學，檢查衝堂特別慢。這個資訊在 metrics 裡根本沒有，是 trace 上**每一筆請求自己帶著的細節**告訴我們的。」

### 4. 從 trace 跳到 log（約 1 分鐘）

回到一筆慢的 trace，在「檢查衝堂」或 `POST /enroll` 那一行點右邊的 **Logs for this span**（藍色的連結圖示）。

右邊會打開 Loki，顯示**同一個 trace ID** 的那一行 log：

```
trace_id=4bf9… 加選 student=s0937 course=資料結構 result=success enrolled=25 duration=3.02s
```

> 「log 裡的 trace ID 跟這筆 trace 一樣。三種資料靠同一個編號串起來：metrics 發現『變慢了』，trace 找到『慢在哪、誰慢』，log 留下『那一筆到底發生什麼事』。這就是 o11y。」

## 收尾

```bash
docker compose down
```

資料都存在容器裡，`down` 之後就清空。下次 `up` 會重新開始累積。

## 調整

| 想改什麼 | 改哪裡 |
|---|---|
| 慢的同學多久後加入 | `compose.yaml` 的 `HEAVY_START_S`（預設 30 秒） |
| 每秒幾個請求 | `compose.yaml` 的 `RPS`（預設 5） |
| 慢多久、從幾門開始慢 | `app/app.py` 的「檢查衝堂」那一段 |

改完 `app/` 底下的檔案要加 `--build`：`docker compose up -d --build`。

## 出問題時

- **Dashboard 沒有資料**：剛啟動的前 30 秒是正常的。超過 1 分鐘還沒有，看 `docker compose logs enroll`。
- **找不到 `{ duration > 2s }` 的 trace**：還沒過 30 秒，慢的同學還沒加入。
- **看 enroll 有沒有在處理請求**：`docker compose logs -f enroll`，每一行就是一次加選。
