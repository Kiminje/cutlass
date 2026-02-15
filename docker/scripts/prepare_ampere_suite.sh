#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <cutlass_source_dir> <suite_output_dir>" >&2
  exit 1
fi

cutlass_source_dir="$(realpath "$1")"
suite_output_dir="$2"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"
ampere_dir_list="${repo_root}/trace_apps/ampere_suite/ampere_dirs.txt"

if [[ ! -f "${ampere_dir_list}" ]]; then
  echo "Missing ampere dir list: ${ampere_dir_list}" >&2
  exit 1
fi

if [[ ! -d "${cutlass_source_dir}/examples" ]]; then
  echo "Invalid CUTLASS source directory: ${cutlass_source_dir}" >&2
  exit 1
fi

python3 - "${cutlass_source_dir}" "${suite_output_dir}" "${ampere_dir_list}" <<'PY'
import pathlib
import re
import shutil
import sys

cutlass = pathlib.Path(sys.argv[1])
suite = pathlib.Path(sys.argv[2])
dir_list_file = pathlib.Path(sys.argv[3])
examples = cutlass / "examples"

ampere_dirs = []
for line in dir_list_file.read_text().splitlines():
  line = line.strip()
  if line and not line.startswith("#"):
    ampere_dirs.append(line)

if not ampere_dirs:
  raise SystemExit("No ampere directories listed.")

if suite.exists():
  shutil.rmtree(suite)
suite.mkdir(parents=True, exist_ok=True)

common_src = examples / "common"
common_dst = suite / "common"
common_dst.mkdir(parents=True, exist_ok=True)
for name in ("helper.h", "gather_tensor.hpp"):
  src = common_src / name
  if src.exists():
    shutil.copy2(src, common_dst / name)

accepted_sources = []
report_rows = []

tensor_re = re.compile(r"OpClassTensorOp|SM80_[0-9]+x[0-9]+x[0-9]+|tensor core", re.IGNORECASE)
async_re = re.compile(r"cp_async|CpAsync|MainloopSm80CpAsync|mma_multistage")
sm80_re = re.compile(r"\bSm80\b|SM80_")
numstages_re = re.compile(r"NumStages\s*=\s*([0-9]+)")

for dir_name in ampere_dirs:
  src_dir = examples / dir_name
  if not src_dir.is_dir():
    raise SystemExit(f"Missing ampere example directory in source tree: {src_dir}")

  dst_dir = suite / dir_name
  shutil.copytree(src_dir, dst_dir)

  merged = []
  for path in sorted(dst_dir.rglob("*")):
    if path.suffix.lower() in {".cu", ".h", ".hpp", ".cuh", ".inl"}:
      merged.append(path.read_text(errors="ignore"))
  text = "\n".join(merged)

  tensor_ok = bool(tensor_re.search(text))
  async_explicit = bool(async_re.search(text))
  has_sm80 = bool(sm80_re.search(text))
  stage_values = [int(v) for v in numstages_re.findall(text)]
  async_infer = async_explicit or (has_sm80 and any(v >= 2 for v in stage_values))
  accepted = tensor_ok and async_infer

  if accepted:
    for cu in sorted(dst_dir.glob("*.cu")):
      accepted_sources.append(cu.relative_to(suite).as_posix())
  else:
    shutil.rmtree(dst_dir)

  report_rows.append((dir_name, tensor_ok, async_explicit, async_infer, accepted))

if not accepted_sources:
  raise SystemExit("No accepted Ampere applications found after TensorCore+async filtering.")

(suite / "accepted_sources.txt").write_text("\n".join(accepted_sources) + "\n")

report_lines = [
  "# Ampere Suite Filter Report",
  "",
  "| Directory | TensorCore Signal | Async Explicit | Async Inferred | Accepted |",
  "|---|---:|---:|---:|---:|",
]
for row in report_rows:
  report_lines.append(
    f"| {row[0]} | {'yes' if row[1] else 'no'} | {'yes' if row[2] else 'no'} | {'yes' if row[3] else 'no'} | {'yes' if row[4] else 'no'} |"
  )
(suite / "filter_report.md").write_text("\n".join(report_lines) + "\n")

print(f"[prepare-ampere-suite] accepted directories: {sum(1 for r in report_rows if r[4])}/{len(report_rows)}")
print(f"[prepare-ampere-suite] accepted applications: {len(accepted_sources)}")
print(f"[prepare-ampere-suite] manifest: {suite / 'accepted_sources.txt'}")
print(f"[prepare-ampere-suite] report: {suite / 'filter_report.md'}")
PY

