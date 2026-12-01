#!/usr/bin/env bash
# Run on the test VM: apply each step snapshot in order and assert expected behaviour.
# 用法：把 nginx-lab/ 放到 VM 的 ~/nginx-lab、steps/ 放到 ~/steps，然後 ssh <vm> 'bash -s' < verify-steps.sh
set -u
cd ~/nginx-lab
pass=0; fail=0
ok(){ echo "PASS $*"; pass=$((pass+1)); }
ko(){ echo "FAIL $*"; fail=$((fail+1)); }
chk(){ local d="$1"; shift; if eval "$@" >/dev/null 2>&1; then ok "$d"; else ko "$d"; fi; }
apply(){ cp ~/steps/$1/compose.yaml .; cp ~/steps/$1/prometheus/* prometheus/ 2>/dev/null; docker compose up -d >/dev/null 2>&1 || ko "$1 up"; }
q(){ curl -s --get http://localhost:9090/api/v1/query --data-urlencode "query=$1" | python3 -c 'import json,sys;r=json.load(sys.stdin)["data"]["result"];print(r[0]["value"][1] if r else "EMPTY")'; }
target(){ curl -s http://localhost:9090/api/v1/targets | python3 -c "import json,sys;t=[x for x in json.load(sys.stdin)['data']['activeTargets'] if x['labels']['job']=='$1'];print(t[0]['health'] if t else 'NONE', t[0].get('lastError','') if t else '')"; }
waitfor(){ for i in $(seq 1 ${3:-30}); do eval "$2" >/dev/null 2>&1 && { ok "$1"; return; }; sleep 2; done; ko "$1"; }

apply step-1-nginx
waitfor "1 welcome page" 'curl -s localhost:8080 | grep -q "Welcome to nginx"'
chk "1 stub_status" 'curl -s localhost:8081/stub_status | grep -q "Active connections"'

apply step-2-exporter
waitfor "2 exporter nginx_up 1" 'curl -s localhost:9113/metrics | grep -qx "nginx_up 1"'
chk "2 requests_total present" 'curl -s localhost:9113/metrics | grep -q "^nginx_http_requests_total "'

apply step-3-prometheus
waitfor "3 nginx target UP" '[ "$(target nginx | cut -d" " -f1)" = up ]'
waitfor "3 query nginx_http_requests_total" '[ "$(q nginx_http_requests_total)" != EMPTY ]'
( end=$((SECONDS+70)); while (( SECONDS<end )); do curl -s -o /dev/null localhost:8080; done ) 
r=$(q 'rate(nginx_http_requests_total[1m])'); echo "INFO rate after 70s curl loop = $r"
chk "3 rate > 20 rps" "python3 -c 'import sys;sys.exit(0 if float(\"$r\")>20 else 1)'"

apply step-4-node-naive; docker compose restart prometheus >/dev/null 2>&1
waitfor "4 node target UP" '[ "$(target node | cut -d" " -f1)" = up ]'
sleep 6
echo "INFO nproc=$(nproc) prom=$(q 'count(node_cpu_seconds_total{mode="idle"})')"
echo "INFO mem free=$(free -b | awk '/Mem:/{print $2}') prom=$(q node_memory_MemTotal_bytes)"
chk "4 naive root fs EMPTY" '[ "$(q "node_filesystem_size_bytes{mountpoint=\"/\"}")" = EMPTY ]'
chk "4 naive cpu == nproc" '[ "$(q "count(node_cpu_seconds_total{mode=\"idle\"})")" = "$(nproc)" ]'

apply step-4-node-naive  # keep prometheus.yml with node-exporter:9100 target, swap compose to fixed
cp ~/steps/step-5-node-fixed/compose.yaml .; docker compose up -d >/dev/null 2>&1 || ko "5 up fixed"
waitfor "5 pitfall: node DOWN with lookup error" 'target node | grep -q "server misbehaving\|no such host"'
echo "INFO pitfall error: $(target node)"
cp ~/steps/step-5-node-fixed/prometheus/prometheus.yml prometheus/; docker compose restart prometheus >/dev/null 2>&1
waitfor "5 node UP via host.docker.internal" '[ "$(target node | cut -d" " -f1)" = up ]'
sleep 6
chk "5 fixed root fs == df" '[ "$(q "node_filesystem_size_bytes{instance=\"host.docker.internal:9100\",mountpoint=\"/\"}")" = "$(df -B1 --output=size / | tail -1 | tr -d " ")" ]'

apply step-6-alert; docker compose restart prometheus >/dev/null 2>&1
astate(){ curl -s http://localhost:9090/api/v1/rules | python3 -c 'import json,sys;g=json.load(sys.stdin)["data"]["groups"];r=[x for gg in g for x in gg["rules"] if x["name"]=="NginxDown"];print(r[0]["state"] if r else "NONE")'; }
waitfor "6 rule inactive" '[ "$(astate)" = inactive ]'
docker compose stop nginx >/dev/null 2>&1; t0=$SECONDS
waitfor "6 pending" '[ "$(astate)" = pending ]' 20; echo "INFO pending after $((SECONDS-t0))s"
echo "INFO up{job=nginx} while nginx stopped = $(q 'up{job="nginx"}') nginx_up=$(q nginx_up)"
waitfor "6 firing" '[ "$(astate)" = firing ]' 40; echo "INFO firing after $((SECONDS-t0))s"
docker compose start nginx >/dev/null 2>&1
waitfor "6 back to inactive" '[ "$(astate)" = inactive ]'

apply step-7-grafana
waitfor "7 grafana health" 'curl -s localhost:3000/api/health | grep -q ok' 60
chk "7 dashboard provisioned" 'curl -s localhost:3000/api/dashboards/uid/nginx-lab | grep -q "Nginx 監控"'
for e in 'rate(nginx_http_requests_total[1m])' nginx_connections_active nginx_up '1 - avg(rate(node_cpu_seconds_total{mode="idle"}[1m]))' '1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes'; do
  r=$(curl -s -G localhost:3000/api/datasources/proxy/uid/prometheus/api/v1/query --data-urlencode "query=$e" | python3 -c 'import json,sys;print(len(json.load(sys.stdin)["data"]["result"]))' 2>/dev/null)
  chk "7 panel query via grafana: $e" '[ "${r:-0}" -ge 1 ]'
done
echo "RESULT pass=$pass fail=$fail"
