#!/usr/bin/env bash
# Runs one named scenario against an allowlisted staging host.
# The production host is refused here and again inside the k6 scripts.
set -euo pipefail

scenario="${1:-}"
case "$scenario" in
  a|baseline) script="scenarios/a_baseline.js" ;;
  b|moderate) script="scenarios/b_moderate.js" ;;
  c|target) script="scenarios/c_production_target.js" ;;
  d|concurrency) script="scenarios/d_high_concurrency.js" ;;
  e|stress) script="scenarios/e_stress.js" ;;
  f|spike) script="scenarios/f_spike.js" ;;
  g|soak) script="scenarios/g_soak.js" ;;
  h|full-journey) script="scenarios/h_full_customer_journey.js" ;;
  *)
    echo "Usage: $0 a|b|c|d|e|f|g|h" >&2
    exit 1
    ;;
esac

if [[ -z "${LUQMA_BASE_URL:-}" ]]; then
  echo "LUQMA_BASE_URL is required and must be staging, not production." >&2
  exit 1
fi

host="$(printf '%s' "$LUQMA_BASE_URL" | sed -E 's#^https://([^/:]+).*#\1#' | tr '[:upper:]' '[:lower:]')"
if [[ "$host" == "luqma-api.runasp.net" || "$host" == *.runasp.net || "$host" == "runasp.net" ]]; then
  echo "Refusing to load-test the production host." >&2
  exit 1
fi

cd "$(dirname "$0")"
exec k6 run "$script"
