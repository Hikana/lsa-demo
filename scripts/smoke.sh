#!/usr/bin/env bash
# 端到端冒煙測試：在乾淨的 Ubuntu 24.04 + Docker 上，用 solution 分支依序跑講義第 1～8 步。
# 每一步改 compose.yaml 的 include 清單（和學生一樣逐步加上去），每個斷言印 PASS/FAIL。
# 有任何 FAIL 時以非 0 結束。結束時把 compose.yaml、prometheus.yml 還原成 git 裡的版本。
#
# 用法（在 repo 根目錄或任何地方）：scripts/smoke.sh
# 注意：會先 docker compose down -v，清掉這個專案的所有容器和 volume。
set -uo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
PROM=http://localhost:9090
GRAFANA=http://localhost:3000
APP=http://localhost:8000
OVR=$(mktemp --suffix=.yaml)
FAILS=0
PASSES=0

# loadgen 的時間縮短，冒煙測試才不用等 1 分鐘
cat > "$OVR" <<'YAML'
services:
  loadgen:
    environment:
      PEAK_START_S: "5"
      PEAK_DURATION_S: "180"
YAML
USE_OVR=0

restore() {
  git -C "$ROOT" checkout -- compose.yaml prometheus/prometheus.yml 2>/dev/null
  rm -f "$OVR"
}
trap restore EXIT

log()  { printf '\n=== %s\n' "$*"; }
pass() { PASSES=$((PASSES + 1)); printf 'PASS  %s\n' "$*"; }
fail() { FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
check() {  # check <描述> <指令...>
  local desc=$1; shift
  if "$@"; then pass "$desc"; else fail "$desc"; fi
}

dc() {
  if (( USE_OVR )); then
    docker compose -f compose.yaml -f "$OVR" "$@"
  else
    docker compose -f compose.yaml "$@"
  fi
}

set_includes() {  # set_includes <檔案...>
  { echo "include:"; for f in "$@"; do echo "  - $f"; done; } > compose.yaml
}

# 改 node job 的 target（就地覆寫，不換 inode）
set_node_target() {
  python3 - "$1" <<'PY'
import sys
p = "prometheus/prometheus.yml"
s = open(p).read()
new = '"%s"' % sys.argv[1]
for old in ('"host.docker.internal:9100"', '"node-exporter:9100"'):
    s = s.replace(old, new)
with open(p, "r+") as f:
    f.seek(0); f.write(s); f.truncate()
PY
}

prom_reload() { curl -fsS -X POST "$PROM/-/reload" >/dev/null; }

# 回傳 PromQL 即時查詢的第一個值（沒有結果時回空字串）
pq() {
  curl -fsS -G "$PROM/api/v1/query" --data-urlencode "query=$1" 2>/dev/null | python3 -c '
import json, sys
try:
    r = json.load(sys.stdin)["data"]["result"]
    print(r[0]["value"][1] if r else "")
except Exception:
    print("")'
}

# wait_until <逾時秒數> <指令...>：每 2 秒重試，成功回 0
wait_until() {
  local t=$1; shift
  local end=$((SECONDS + t))
  while (( SECONDS < end )); do
    "$@" && return 0
    sleep 2
  done
  return 1
}

pq_eq()  { [[ "$(pq "$1")" == "$2" ]]; }
pq_gt()  { local v; v=$(pq "$1"); [[ -n "$v" ]] && python3 -c "import sys; sys.exit(0 if float('$v') > float('$2') else 1)"; }
pq_has() { [[ -n "$(pq "$1")" ]]; }
http_ok() { curl -fsS -o /dev/null "$1" 2>/dev/null; }

target_health() {  # target_health <job>：印出 health 與 lastError
  curl -fsS "$PROM/api/v1/targets?state=active" | python3 -c '
import json, sys
for t in json.load(sys.stdin)["data"]["activeTargets"]:
    if t["labels"].get("job") == sys.argv[1]:
        print(t["health"] + "\t" + t["scrapeUrl"] + "\t" + t.get("lastError", ""))' "$1"
}

# 對 /enroll 計時一次，印出秒數
enroll_time() {
  curl -s -o /dev/null -w '%{time_total}' -X POST "$APP/enroll" \
    --data "course_id=$1&student_id=$2"
}

# ---------------------------------------------------------------- 準備
log "清掉舊的狀態"
set_includes app/compose.yaml prometheus/compose.yaml node-exporter/compose.yaml \
  loadgen/compose.yaml grafana/compose.yaml
dc down -v --remove-orphans >/dev/null 2>&1
git checkout -- prometheus/prometheus.yml

# ---------------------------------------------------------------- 第 1、2 步：app
log "第 1～2 步：選課服務與 /metrics"
set_includes app/compose.yaml
dc up -d --build --quiet-pull >/dev/null 2>&1 || fail "docker compose up（app）"
check "選課首頁 :8000/ 回 200" wait_until 60 http_ok "$APP/"
curl -fsS -o /dev/null -X POST "$APP/enroll" --data 'course_id=IM201&student_id=s110000001'
check ":8000/metrics 包含 course_enroll_total" \
  bash -c "curl -fsS $APP/metrics | grep -q '^course_enroll_total{'"

# ---------------------------------------------------------------- 第 3 步：Prometheus
log "第 3 步：Prometheus 抓選課服務"
set_includes app/compose.yaml prometheus/compose.yaml
dc up -d --quiet-pull >/dev/null 2>&1 || fail "docker compose up（prometheus）"
check "Prometheus 就緒" wait_until 60 http_ok "$PROM/-/ready"
check 'up{job="course-app"} == 1' wait_until 30 pq_eq 'up{job="course-app"}' 1

# ---------------------------------------------------------------- 第 4 步：天真版 node-exporter
log "第 4 步：天真版 node-exporter（target 用 node-exporter:9100）"
set_includes app/compose.yaml prometheus/compose.yaml node-exporter/compose.naive.yaml
set_node_target node-exporter:9100
dc up -d --quiet-pull >/dev/null 2>&1 || fail "docker compose up（naive node-exporter）"
check "reload 設定（node-exporter:9100）" prom_reload
check 'up{job="node"} == 1（天真版）' wait_until 30 pq_eq 'up{job="node"}' 1
echo "  天真版 count(node_cpu_seconds_total{mode=\"idle\"}) = $(pq 'count(node_cpu_seconds_total{mode="idle"})')"
echo "  天真版 node_filesystem_size_bytes{mountpoint=\"/\"} = $(pq 'node_filesystem_size_bytes{mountpoint="/"}')"

# ---------------------------------------------------------------- 第 5 步：修正版 + 第二個坑
log "第 5 步：換成修正版，先不改 target（第二個坑）"
set_includes app/compose.yaml prometheus/compose.yaml node-exporter/compose.yaml
dc up -d --quiet-pull >/dev/null 2>&1 || fail "docker compose up（fixed node-exporter）"
check '忘了改 target 時 up{job="node"} 變成 0' wait_until 30 pq_eq 'up{job="node"}' 0
echo "  Targets 頁的錯誤：$(target_health node | cut -f3)"

log "第 5 步：target 改成 host.docker.internal:9100"
set_node_target host.docker.internal:9100
check "reload 設定（host.docker.internal:9100）" prom_reload
check 'up{job="node"} == 1（修正版）' wait_until 30 pq_eq 'up{job="node"}' 1
check "修正版看得到主機的網卡（node_network_info 不只 eth0/lo）" \
  pq_gt 'count(node_network_info{device!~"lo|eth0"})' 0

# ---------------------------------------------------------------- Prometheus 資料保存
log "Prometheus 重建容器後資料還在（named volume）"
wait_until 60 pq_gt 'count_over_time(up{job="course-app"}[1h])' 9
before=$(pq 'count_over_time(up{job="course-app"}[1h])')
dc up -d --force-recreate prometheus >/dev/null 2>&1
wait_until 60 http_ok "$PROM/-/ready"
sleep 6
after=$(pq 'count_over_time(up{job="course-app"}[1h])')
echo "  重建前 $before 筆樣本，重建後 $after 筆"
check "重建後樣本數沒有歸零（$before → $after）" \
  python3 -c "import sys; sys.exit(0 if '$after' and '$before' and float('$after') >= float('$before') else 1)"

# ---------------------------------------------------------------- 第 6 步：loadgen
log "第 6 步：loadgen（尖峰 5 秒後開始，持續 180 秒）"
set_includes app/compose.yaml prometheus/compose.yaml node-exporter/compose.yaml loadgen/compose.yaml
USE_OVR=1
dc up -d --build --quiet-pull >/dev/null 2>&1 || fail "docker compose up（loadgen）"
check 'sum(rate(course_enroll_total[1m])) > 20' \
  wait_until 120 pq_gt 'sum(rate(course_enroll_total[1m]))' 20
echo "  目前 sum(rate(course_enroll_total[1m])) = $(pq 'sum(rate(course_enroll_total[1m]))')"

log "尖峰期間的延遲抽查（curl 計時）"
slow_ok=1; fast_ok=1
for i in 1 2 3 4 5; do
  tf=$(enroll_time IM201 "s11000000$i")
  ts=$(enroll_time GE101 "s10800000$i")
  echo "  IM201/s110：${tf}s   GE101/s108：${ts}s"
  python3 -c "import sys; sys.exit(0 if float('$tf') < 1 else 1)" || fast_ok=0
  python3 -c "import sys; sys.exit(0 if 2.4 <= float('$ts') <= 3.5 else 1)" || slow_ok=0
done
for c in IM305 CS110 MG220 GE101; do
  tf=$(enroll_time "$c" s112000001)
  echo "  $c/s112：${tf}s"
  python3 -c "import sys; sys.exit(0 if float('$tf') < 1 else 1)" || fast_ok=0
done
tf=$(enroll_time GE101 s109000001); echo "  GE101/s109：${tf}s"
python3 -c "import sys; sys.exit(0 if 2.4 <= float('$tf') <= 3.5 else 1)" || slow_ok=0
check "尖峰期間非 bug 群的請求都 < 1s" test "$fast_ok" = 1
check "尖峰期間 GE101 + s108/s109 的請求約 2.5～3s" test "$slow_ok" = 1

# ---------------------------------------------------------------- 第 7 步：告警
log "第 7 步：docker compose stop app，45 秒內 CourseAppDown 要 firing"
dc stop app >/dev/null 2>&1
t0=$SECONDS
if wait_until 45 pq_has 'ALERTS{alertname="CourseAppDown",alertstate="firing"}'; then
  pass "CourseAppDown 在 $((SECONDS - t0)) 秒內 firing"
else
  fail "CourseAppDown 45 秒內沒有 firing（目前狀態：$(pq 'ALERTS{alertname="CourseAppDown"}')）"
fi
dc start app >/dev/null 2>&1
check "app 重新啟動後 up 回到 1" wait_until 30 pq_eq 'up{job="course-app"}' 1

# ---------------------------------------------------------------- 第 8 步：Grafana
log "第 8 步：Grafana"
set_includes app/compose.yaml prometheus/compose.yaml node-exporter/compose.yaml \
  loadgen/compose.yaml grafana/compose.yaml
dc up -d --quiet-pull >/dev/null 2>&1 || fail "docker compose up（grafana）"
check "Grafana /api/health 正常" \
  wait_until 90 bash -c "curl -fsS $GRAFANA/api/health 2>/dev/null | grep -q '\"database\": *\"ok\"'"
# Grafana 13 的 /api/dashboards/home 只回 redirectUri（/d/default-home-dashboard/...），
# 首頁內容要從新版 dashboard API 讀
home_title() {
  curl -fsS "$GRAFANA/api/dashboards/home" | grep -q default-home-dashboard &&
  curl -fsS "$GRAFANA/apis/dashboard.grafana.app/v1beta1/namespaces/default/dashboards/default-home-dashboard" |
    python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin)["spec"]["title"] == "選課系統" else 1)'
}
check "匿名首頁就是「選課系統」儀表板" wait_until 30 home_title

grafana_panels_have_data() {
  curl -fsS "$GRAFANA/api/dashboards/uid/course" | python3 -c '
import json, sys, urllib.request
d = json.load(sys.stdin)["dashboard"]
bad = 0
for p in d["panels"]:
    for t in p.get("targets", []):
        body = json.dumps({"from": "now-5m", "to": "now", "queries": [{
            "refId": "A", "datasource": {"type": "prometheus", "uid": "prometheus"},
            "expr": t["expr"], "intervalMs": 15000, "maxDataPoints": 100}]}).encode()
        req = urllib.request.Request(sys.argv[1] + "/api/ds/query", data=body,
                                     headers={"Content-Type": "application/json"})
        try:
            r = json.load(urllib.request.urlopen(req, timeout=10))
            frames = r["results"]["A"].get("frames", [])
            n = sum(len(f["data"]["values"][0]) for f in frames if f["data"].get("values"))
        except Exception as e:
            n = 0
            print("    錯誤：", e)
        print("    %-24s %4d 個點" % (p["title"], n))
        bad += n == 0
sys.exit(1 if bad else 0)' "$GRAFANA"
}
check "儀表板每個 panel 透過 Grafana 都查得到資料" wait_until 30 grafana_panels_have_data

# ---------------------------------------------------------------- 結果
log "結果：$PASSES 個 PASS、$FAILS 個 FAIL"
(( FAILS == 0 ))
