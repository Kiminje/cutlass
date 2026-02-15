#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <app_name_or_path> [app_args...]" >&2
  echo "Example: $0 cutlass4_14_ampere_tf32_tensorop_gemm --m=2048 --n=2048 --k=2048 --iterations=5" >&2
  exit 1
fi

image="${CUTLASS_TRACE_IMAGE:-cutlass-trace:cuda12.8}"
app="$1"
shift

if [[ "${app}" != /* ]]; then
  app="/usr/local/bin/${app}"
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"
output_dir="${CUTLASS_NCU_OUT_DIR:-${repo_root}/profiles/ncu}"
session_name="${NCU_SESSION_NAME:-cutlass_profile}"
mkdir -p "${output_dir}"
output_dir="$(cd "${output_dir}" && pwd)"

echo "[profile_ncu] image: ${image}"
echo "[profile_ncu] host output dir: ${output_dir}"
echo "[profile_ncu] session: ${session_name}"

if ! docker run --rm --gpus all \
  --user "$(id -u):$(id -g)" \
  -e HOME=/tmp \
  --cap-add=SYS_ADMIN \
  --security-opt seccomp=unconfined \
  -v "${output_dir}:/profiles" \
  "${image}" \
  /usr/local/cuda/bin/ncu \
  --export "/profiles/${session_name}" \
  --force-overwrite \
  --target-processes all \
  --set full \
  "${app}" \
  "$@"; then
  echo "[profile_ncu] profiling command failed. Check image tag and GPU runtime availability." >&2
  exit 1
fi

report_path="${output_dir}/${session_name}.ncu-rep"
if [[ -f "${report_path}" ]]; then
  echo "[profile_ncu] report: ${report_path}"
else
  echo "[profile_ncu] report file not generated (no kernels/profiled target)." >&2
  echo "[profile_ncu] checked path: ${report_path}" >&2
fi
