#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# scripts/test-check-catalog-image-pins.sh — behavioural suite for
# scripts/check-catalog-image-pins.sh.
#
# Each case plants a small scratch repository holding a catalog, commits the versions the
# publish marker names as published, then adds the version under test, runs the check and
# asserts the exact verdict: the exit code and, for a refusal, the file and line named.
# A planted case must fail and a clean one must pass, so a green run shows the detector
# sees each spelling it claims to and leaves alone each it says it does.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHECK="$ROOT/scripts/check-catalog-image-pins.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
fails=0

# repo NAME [untagged] — a scratch repository holding aggrega-catalog/, with the publish
# marker on a first commit that publishes no version (unless "untagged"). Prints its path.
repo() {
  local d="$WORK/$1"
  mkdir -p "$d/aggrega-catalog/recipe/t/r"
  git -C "$d" init -q
  git -C "$d" config user.email t@example.invalid
  git -C "$d" config user.name t
  : > "$d/aggrega-catalog/.keep"
  git -C "$d" add -A && git -C "$d" commit -q -m base
  [ "${2:-}" = untagged ] || git -C "$d" tag catalog-published
  printf '%s' "$d"
}
# recipe REPO VERSION — writes recipe/t/r/VERSION/recipe.yaml from stdin.
recipe() {
  local f="$1/aggrega-catalog/recipe/t/r/$2/recipe.yaml"
  mkdir -p "$(dirname "$f")"
  { printf '%s\n' 'spec:' '  workload: |'; cat; } > "$f"
}
# publish REPO — commits everything as the published state and tags the marker.
publish() {
  git -C "$1" add -A && git -C "$1" commit -q -m published && git -C "$1" tag -f catalog-published >/dev/null
}
# expect NAME REPO WANT NEEDLE... — runs the check on REPO and asserts the exit code and
# that the output holds every needle.
expect() {
  local name="$1" d="$2" want="$3" out rc n; shift 3
  out="$("$CHECK" --catalog "$d/aggrega-catalog" 2>&1)"; rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL $name: exit $rc, wanted $want"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1)); return
  fi
  for n in "$@"; do
    if ! printf '%s' "$out" | grep -qF -- "$n"; then
      echo "FAIL $name: output lacks: $n"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1)); return
    fi
  done
  echo "ok   $name"
}

# --- refused ---
d="$(repo pip-unpinned)"; recipe "$d" 1.0.0 <<'Y'
    args: ["-c", "pip install --no-cache-dir foo && run"]
Y
expect pip-unpinned "$d" 1 'recipe/t/r/1.0.0/recipe.yaml:3:' 'foo'

d="$(repo pip-extra-unpinned)"; recipe "$d" 1.0.0 <<'Y'
    args: ["-c", "pip install --quiet 'huggingface_hub[cli]' && run"]
Y
expect pip-extra-unpinned "$d" 1 'recipe/t/r/1.0.0/recipe.yaml:3:' "huggingface_hub[cli]"

d="$(repo pip-second-package)"; recipe "$d" 1.0.0 <<'Y'
    args: ["-c", "pip3 install a==1.0 b && run"]
Y
expect pip-second-package "$d" 1 'recipe/t/r/1.0.0/recipe.yaml:3:' 'b'

d="$(repo python-m-pip)"; recipe "$d" 1.0.0 <<'Y'
    args: ["-c", "python -m pip install requests"]
Y
expect python-m-pip "$d" 1 'recipe/t/r/1.0.0/recipe.yaml:3:' 'requests'

d="$(repo image-latest)"; recipe "$d" 1.0.0 <<'Y'
    image: "registry.example/x:latest"
Y
expect image-latest "$d" 1 'recipe/t/r/1.0.0/recipe.yaml:3:' 'latest tag'

d="$(repo default-latest)"; mkdir -p "$d/aggrega-catalog/component/c/x/1.0.0"
printf '%s\n' 'spec:' '  schema:' '    infra:' '      engine_version:' '        default: "latest"' > "$d/aggrega-catalog/component/c/x/1.0.0/component.yaml"
expect default-latest "$d" 1 'component/c/x/1.0.0/component.yaml:5:' 'latest'

# --- clean ---
d="$(repo pinned-clean)"; recipe "$d" 1.0.0 <<'Y'
    args: ["-c", "pip install --no-cache-dir --quiet 'huggingface_hub==2.6.0' && run"]
    image: "registry.example/x:1.2.3"
Y
expect pinned-clean "$d" 0 'checked'

d="$(repo option-argument)"; recipe "$d" 1.0.0 <<'Y'
    args: ["-c", "pip install -r requirements.txt foo==1 --index-url https://idx.example/simple"]
Y
expect option-argument "$d" 0 'checked'

d="$(repo comment-only)"; recipe "$d" 1.0.0 <<'Y'
    # engine_version selects a tag, never :latest; pip install foo is not run here
    image: "registry.example/x:1.2.3"
Y
expect comment-only "$d" 0 'checked'

# --- a version the marker names as published is final, and judged by no one ---
d="$(repo grandfathered)"; recipe "$d" 1.0.0 <<'Y'
    args: ["-c", "pip install foo"]
Y
publish "$d"
recipe "$d" 1.0.1 <<'Y'
    args: ["-c", "pip install foo==1.0"]
Y
expect grandfathered "$d" 0 'checked' 'grandfathered'

# the same unpinned line in a version the marker does not name is refused
d="$(repo new-version-refused)"; recipe "$d" 1.0.0 <<'Y'
    args: ["-c", "pip install foo"]
Y
publish "$d"
recipe "$d" 1.0.1 <<'Y'
    args: ["-c", "pip install foo"]
Y
expect new-version-refused "$d" 1 'recipe/t/r/1.0.1/recipe.yaml:3:'

# --- no verdict ---
d="$(repo no-marker untagged)"; recipe "$d" 1.0.0 <<'Y'
    image: "registry.example/x:1.2.3"
Y
git -C "$d" add -A && git -C "$d" commit -q -m c
expect no-marker "$d" 2 'catalog-published'

mkdir -p "$WORK/empty/aggrega-catalog"
expect empty-catalog "$WORK/empty" 2 'no YAML file'

if [ "$fails" -gt 0 ]; then echo "$fails case(s) failed"; exit 1; fi
echo "all cases passed"
