#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 3 ]]; then
  echo "Usage: $0 <repo_root> [cutlass4_ref] [cutlass3_ref]" >&2
  exit 1
fi

repo_root="$(realpath "$1")"
cutlass4_ref="${2:-cutlass4}"
cutlass3_ref="${3:-v3.9.2}"

if [[ ! -d "${repo_root}/.git" ]]; then
  echo "Expected a git checkout at ${repo_root}" >&2
  exit 1
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

v3_worktree="/tmp/cutlass-v3-worktree"
v4_worktree="/tmp/cutlass-v4-worktree"
v4_source="${repo_root}"
created_v4_worktree=0

remove_worktree_if_exists() {
  local worktree_path="$1"
  if git -C "${repo_root}" worktree list --porcelain | grep -Fq "worktree ${worktree_path}"; then
    git -C "${repo_root}" worktree remove --force "${worktree_path}"
  fi
}

cleanup() {
  remove_worktree_if_exists "${v3_worktree}"
  if [[ "${created_v4_worktree}" -eq 1 ]]; then
    remove_worktree_if_exists "${v4_worktree}"
  fi
}
trap cleanup EXIT

if [[ "${cutlass4_ref}" != "HEAD" ]]; then
  remove_worktree_if_exists "${v4_worktree}"
  git -C "${repo_root}" worktree add --detach "${v4_worktree}" "${cutlass4_ref}"
  created_v4_worktree=1
  v4_source="${v4_worktree}"
fi

remove_worktree_if_exists "${v3_worktree}"
git -C "${repo_root}" worktree add --detach "${v3_worktree}" "${cutlass3_ref}"

output_v4="${repo_root}/bin/version/4"
output_v3="${repo_root}/bin/version/3"

"${script_dir}/build_one_version.sh" "${v4_source}" "v4" "${output_v4}"
"${script_dir}/build_one_version.sh" "${v3_worktree}" "v3" "${output_v3}"

echo "[build-both-versions] complete"
echo "  v4 binaries: ${output_v4}"
echo "  v3 binaries: ${output_v3}"
