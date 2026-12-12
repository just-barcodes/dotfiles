#!/usr/bin/env bash
# Lint the repo for one machine profile: render every template, apply the
# file targets into a throwaway home, and shellcheck all shell scripts
# (templated ones after rendering). Run by .github/workflows/lint.yml in an
# Arch container; also runs locally:
#   .github/lint.sh desktop|laptop|headless
set -euo pipefail

machine=${1:?usage: lint.sh desktop|laptop|headless}
src=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

headless=false
[ "$machine" = headless ] && headless=true
cat >"$work/chezmoi.toml" <<TOML
[data]
headless = $headless
agentvm = false
machine = "$machine"
TOML

cz() { chezmoi --source="$src" --config="$work/chezmoi.toml" --destination="$work/home" --persistent-state="$work/state.boltdb" "$@"; }
mkdir -p "$work/home" "$work/rendered"
fail=0

echo "== apply file targets ($machine)"
# Renders every non-script template and runs the modify_ scripts. Encrypted
# files are skipped by .chezmoiignore when no encryption is configured.
cz apply --exclude=scripts,externals --no-tty

echo "== ~/.claude/settings.json is valid JSON"
[ ! -e "$work/home/.claude/settings.json" ] || jq -e . "$work/home/.claude/settings.json" >/dev/null

echo "== render and shellcheck script templates"
for f in "$src"/.chezmoiscripts/*.tmpl; do
	out="$work/rendered/$(basename "${f%.tmpl}")"
	cz execute-template <"$f" >"$out" || { echo "render failed: $f" >&2; fail=1; continue; }
	shellcheck -S warning -s bash "$out" || fail=1
done

echo "== shellcheck plain scripts"
mapfile -t plain < <(
	find "$src/.chezmoiscripts" -name '*.sh'
	grep -lE '^#!.*\b(ba)?sh\b' "$src"/dot_local/bin/executable_* "$src"/dot_config/sesh/scripts/*.sh \
		"$src"/dot_local/share/devcontainer-wrapper/bin/* "$src"/dot_claude/statusline-command.sh \
		"$src"/private_dot_ssh/modify_private_config "$src"/install.sh "$src"/.github/lint.sh
)
shellcheck -S warning "${plain[@]}" || fail=1

exit $fail
