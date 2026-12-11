#!/usr/bin/env bash
# Print SPKI SHA-256 pins for an operator-supplied staging host.
# Refuses the current production shared-hosting name. Do not pin a
# wildcard certificate that the app team does not control.
set -euo pipefail

host="${1:-}"
if [[ -z "$host" ]]; then
  echo "Usage: $0 staging-host.example" >&2
  exit 1
fi

normalized="$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]')"
if [[ "$normalized" == "luqma-api.runasp.net" || "$normalized" == *.runasp.net || "$normalized" == "runasp.net" ]]; then
  echo "Refusing to compute pins for the shared production host." >&2
  echo "Move the API to a dedicated domain before pinning." >&2
  exit 1
fi

echo "Pins for ${host}. Embed at least two (current and backup) only after a rotation plan exists."
echo | openssl s_client -connect "${host}:443" -servername "$host" -showcerts 2>/dev/null \
  | awk 'BEGIN{n=0} /BEGIN CERTIFICATE/{n++} {print > ("/tmp/luqma-pin-" n ".pem")}'
for cert in /tmp/luqma-pin-*.pem; do
  [[ -s "$cert" ]] || continue
  subject="$(openssl x509 -in "$cert" -noout -subject 2>/dev/null || true)"
  [[ -n "$subject" ]] || continue
  pin="$(openssl x509 -in "$cert" -pubkey -noout \
    | openssl pkey -pubin -outform der \
    | openssl dgst -sha256 -binary \
    | openssl base64 -A)"
  echo "${subject} sha256/${pin}"
done
rm -f /tmp/luqma-pin-*.pem
