#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "Usage: $0 <cutlass_source_dir> <version_label> <output_dir>" >&2
  exit 1
fi

cutlass_source_dir="$(realpath "$1")"
version_label="$2"
output_dir="$3"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"
trace_app_src="${repo_root}/trace_apps"
prepare_suite_script="${script_dir}/prepare_ampere_suite.sh"

if [[ ! -d "${trace_app_src}" ]]; then
  echo "trace_apps source missing: ${trace_app_src}" >&2
  exit 1
fi

if [[ ! -x "${prepare_suite_script}" ]]; then
  echo "missing or non-executable suite prep script: ${prepare_suite_script}" >&2
  exit 1
fi

if [[ ! -d "${cutlass_source_dir}/include/cutlass" ]]; then
  echo "invalid CUTLASS source dir: ${cutlass_source_dir}" >&2
  exit 1
fi

cuda_archs="${CMAKE_CUDA_ARCHITECTURES:-80;86;89}"
build_dir="/tmp/cutlass-trace-build-${version_label}"
suite_dir="/tmp/cutlass-ampere-suite-${version_label}"
generator="Unix Makefiles"

if command -v ninja >/dev/null 2>&1; then
  generator="Ninja"
fi

rm -rf "${build_dir}"
"${prepare_suite_script}" "${cutlass_source_dir}" "${suite_dir}"

cmake -S "${trace_app_src}" -B "${build_dir}" -G "${generator}" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_CUDA_ARCHITECTURES="${cuda_archs}" \
  -DCUTLASS_SOURCE_DIR="${cutlass_source_dir}" \
  -DAMPERE_SUITE_SOURCE_DIR="${suite_dir}"

cmake --build "${build_dir}" -- -j"$(nproc)"

rm -rf "${output_dir}"
mkdir -p "${output_dir}"
cmake --install "${build_dir}" --prefix "${output_dir}"

mapfile -t binaries < <(find "${output_dir}" -maxdepth 1 -type f -executable | sort)
if [[ "${#binaries[@]}" -eq 0 ]]; then
  echo "no suite binaries were produced in ${output_dir}" >&2
  exit 1
fi

"${script_dir}/static_link_audit.sh" "${binaries[@]}"

echo "[build-one-version] built ${version_label} -> ${output_dir}"
