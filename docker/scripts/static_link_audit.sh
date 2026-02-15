#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <binary> [binary ...]" >&2
  exit 1
fi

blocked_pattern='^lib(cudart|cublas|cublasLt|cudnn|nvrtc).*[.]so'

for binary in "$@"; do
  if [[ ! -x "${binary}" ]]; then
    echo "[static-audit] missing executable: ${binary}" >&2
    exit 1
  fi

  needed="$(
    readelf -d "${binary}" 2>/dev/null |
      awk '/NEEDED/ { gsub(/\[|\]/, "", $NF); print $NF }'
  )"

  if [[ -n "${needed}" ]] && echo "${needed}" | grep -Eq "${blocked_pattern}"; then
    echo "[static-audit] failed: disallowed dynamic CUDA dependency detected in ${binary}" >&2
    echo "${needed}" >&2
    exit 1
  fi

  echo "[static-audit] ok: ${binary}"
done
