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
output_dir="${CUTLASS_NSYS_OUT_DIR:-${repo_root}/profiles/nsys}"
session_name="${NSYS_SESSION_NAME:-cutlass_profile}"
mkdir -p "${output_dir}"
output_dir="$(cd "${output_dir}" && pwd)"

echo "[profile_nsys] image: ${image}"
echo "[profile_nsys] host output dir: ${output_dir}"
echo "[profile_nsys] session: ${session_name}"

if ! docker run --rm --gpus all \
  --user "$(id -u):$(id -g)" \
  -e HOME=/tmp \
  --cap-add=SYS_ADMIN \
  --security-opt seccomp=unconfined \
  -v "${output_dir}:/profiles" \
  "${image}" \
  nsys profile \
  --force-overwrite=true \
  --trace=cuda,nvtx,osrt \
  -o "/profiles/${session_name}" \
  "${app}" \
  "$@"; then
  echo "[profile_nsys] profiling command failed. Ensure 'nsys' is installed in image ${image} and GPU runtime is available." >&2
  exit 1
fi

report_path="${output_dir}/${session_name}.nsys-rep"
if [[ -f "${report_path}" ]]; then
  echo "[profile_nsys] report: ${report_path}"
else
  echo "[profile_nsys] report file not generated." >&2
  echo "[profile_nsys] checked path: ${report_path}" >&2
fi
