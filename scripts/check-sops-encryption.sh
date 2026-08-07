#!/usr/bin/env bash

set -euo pipefail

for command in sops yq; do
  if ! command -v "$command" >/dev/null 2>&1; then
    printf '%s is required to check encrypted files.\n' "$command" >&2
    exit 2
  fi
done

managed_files=()
declare -A seen_files=()
failed=0

while IFS= read -r -d '' config_file; do
  config_directory="$(dirname "$config_file")"
  if ! path_regexes="$(
    yq -r '.creation_rules[]?.path_regex // empty' "$config_file"
  )"; then
    printf 'Unable to read creation rules from %s.\n' "$config_file" >&2
    failed=1
    continue
  fi

  while IFS= read -r path_regex; do
    [[ -n "$path_regex" ]] || continue

    while IFS= read -r -d '' candidate; do
      if [[ "$config_directory" == '.' ]]; then
        relative_path="$candidate"
      else
        relative_path="${candidate#"$config_directory"/}"
      fi

      if [[ "$relative_path" =~ $path_regex ]]; then
        if [[ -z "${seen_files[$candidate]+present}" ]]; then
          managed_files+=("$candidate")
          seen_files["$candidate"]=1
        fi
      fi
    done < <(git ls-files -z -- "$config_directory")
  done <<<"$path_regexes"
done < <(git ls-files -z -- '.sops.yaml' ':(glob)**/.sops.yaml')

for file in "${managed_files[@]}"; do
  status=''
  if ! status="$(sops filestatus "$file" 2>&1)"; then
    printf 'Unable to inspect SOPS file %s: %s\n' "$file" "$status" >&2
    failed=1
  elif [[ "$status" != '{"encrypted":true}' ]]; then
    printf 'SOPS-managed file is not encrypted: %s\n' "$file" >&2
    failed=1
  fi
done

if (( failed != 0 )); then
  exit 1
fi

printf 'Verified %d SOPS-encrypted file(s).\n' "${#managed_files[@]}"
