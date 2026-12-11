#!/usr/bin/env bash
# Шлёт трафик через Envoy-прокси (Gateway API) и печатает версию, которая
# ответила (заголовок X-App-Version). Так в реальном времени видно, как
# стратегия деплоя перераспределяет запросы между 1.0.0 (stable) и 1.1.0 (next).
#
# Доступ к Envoy на minikube x— через port-forward (LoadBalancer без `minikube
# tunnel` остаётся в Pending). Скрипт сам находит сервис прокси и пробрасывает
# локальный порт :18888 (8888 на этой машине занят, поменяйте LOCAL_PORT при нужде).
#
# Использование:
#   ./traffic.sh            # бесконечный цикл (Ctrl-C — стоп)
#   ./traffic.sh 100        # сделать 100 запросов и выйти
#   RATE=0.2 ./traffic.sh   # интервал между запросами, сек (по умолчанию 0.2)
#   HOST=task-tracker.local ./traffic.sh      # маршрут на frontend (UI, /healthz)
#   AUDIENCE=beta ./traffic.sh 20             # A/B: все запросы с X-Audience: beta
set -euo pipefail

NS="${NS:-task-tracker}"
EG_NS="${EG_NS:-envoy-gateway-system}"
LOCAL_PORT="${LOCAL_PORT:-18888}"
RATE="${RATE:-0.2}"
HOST="${HOST:-api.task-tracker.local}"   # api.* — маршрут стратегий; task-tracker.local — основной (frontend)
REQ_PATH="${REQ_PATH:-/api/boards}"      # путь запроса (стратегии матчат префикс /api)
AUDIENCE="${AUDIENCE:-}"                 # непусто -> добавить заголовок X-Audience (для стратегии A/B)
COUNT="${1:-0}"   # 0 = бесконечно

# --- находим Envoy-прокси, созданный для нашего Gateway `eg` -----------------
SVC="$(kubectl get svc -n "$EG_NS" \
  -l gateway.envoyproxy.io/owning-gateway-name=eg \
  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
if [[ -z "$SVC" ]]; then
  echo "Не найден сервис Envoy-прокси для Gateway 'eg' в namespace $EG_NS." >&2
  echo "Убедитесь, что Gateway запрограммирован:" >&2
  echo "  kubectl get gateway -n $NS eg" >&2
  exit 1
fi

# --- порт не должен быть занят другим port-forward ---------------------------
if kubectl version --client >/dev/null 2>&1 && (exec 3<>"/dev/tcp/127.0.0.1/$LOCAL_PORT") 2>/dev/null; then
  exec 3>&- 3<&- || true
  echo "Порт $LOCAL_PORT уже занят (вероятно, чужой port-forward). Закройте его" >&2
  echo "или задайте другой порт: LOCAL_PORT=19000 ./traffic.sh" >&2
  exit 1
fi

echo "Пробрасываю локальный порт :$LOCAL_PORT -> $EG_NS/svc/$SVC:80"
kubectl port-forward -n "$EG_NS" "svc/$SVC" "${LOCAL_PORT}:80" >/tmp/traffic-pf.log 2>&1 &
PF_PID=$!
trap 'echo; echo "Останавливаю port-forward (pid $PF_PID)"; kill "$PF_PID" 2>/dev/null || true' EXIT INT TERM

GW="http://localhost:${LOCAL_PORT}${REQ_PATH}"
curl_args=(-s -m 10 -o /dev/null -D - -H "Host: ${HOST}")
if [[ -n "$AUDIENCE" ]]; then
  curl_args+=(-H "X-Audience: ${AUDIENCE}")
fi

# ждём, пока порт откроется (port-forward взводится не мгновенно)
for _ in $(seq 1 30); do
  if curl -s -m 2 -o /dev/null -H "Host: ${HOST}" "http://localhost:${LOCAL_PORT}${REQ_PATH}"; then break; fi
  sleep 0.5
done

echo "Трафик на $GW (Host: $HOST$( [[ -n "$AUDIENCE" ]] && printf ', X-Audience: %s' "$AUDIENCE" )), интервал ${RATE}s. Ctrl-C — остановить."
echo "-------------------------------------------------------------------"

i=0
while :; do
  ver="$(curl "${curl_args[@]}" "$GW" 2>/dev/null | tr -d '\r' | awk 'BEGIN{v="<нет ответа>"} tolower($0) ~ /^x-app-version:/{v=substr($0,16)} END{print v}' || true)"
  printf '%s | X-App-Version: %s\n' "$(date +%H:%M:%S)" "$ver"
  i=$((i + 1))
  if [[ "$COUNT" -gt 0 && "$i" -ge "$COUNT" ]]; then break; fi
  sleep "$RATE"
done
