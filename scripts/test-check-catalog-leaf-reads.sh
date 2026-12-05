#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# scripts/test-check-catalog-leaf-reads.sh — behavioural suite for
# scripts/check-catalog-leaf-reads.sh.
#
# Each case plants a small scratch catalog (a Recipe, and where the case needs one the
# Component it implements), runs the check against it with --catalog, and asserts the
# exact verdict: the exit code and, for a refusal, the file, line, scalar path and key
# named. A planted case must fail and a clean one must pass, so a green run shows the
# detector sees each spelling it claims to and leaves alone each it says it does.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHECK="$ROOT/scripts/check-catalog-leaf-reads.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
fails=0

# component_schema DIR KEYSPEC — writes component/core/x/1.0.0/component.yaml under DIR.
# KEYSPEC "none" declares no infra key; "nodefault" declares `n` without a default;
# "default" declares `n` with one.
component() {
  local dir="$1" mode="$2" f
  f="$dir/component/core/x/1.0.0/component.yaml"
  mkdir -p "$(dirname "$f")"
  case "$mode" in
    none)      printf '%s\n' 'spec:' '  schema:' '    infra:' '      properties:' '        other:' '          type: string' > "$f" ;;
    nodefault) printf '%s\n' 'spec:' '  schema:' '    infra:' '      properties:' '        n:' '          type: integer' > "$f" ;;
    default)   printf '%s\n' 'spec:' '  schema:' '    infra:' '      properties:' '        n:' '          type: integer' '          default: 1' > "$f" ;;
  esac
}

# run_case NAME EXPECTED_EXIT NEEDLE COMPONENT_MODE  (the Recipe's spec body on stdin)
run_case() {
  local name="$1" want="$2" needle="$3" mode="${4:-none}" dir out rc f
  dir="$WORK/$name"; mkdir -p "$dir/recipe/t/r/1.0.0"
  f="$dir/recipe/t/r/1.0.0/recipe.yaml"
  { printf '%s\n' 'spec:' '  implements: core/x:1.0.0'; cat; } > "$f"
  [ "$mode" = "absent" ] || component "$dir" "$mode"
  out="$("$CHECK" --catalog "$dir" 2>&1)"; rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL $name: exit $rc, wanted $want"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1)); return
  fi
  if [ -n "$needle" ] && ! printf '%s' "$out" | grep -qF -- "$needle"; then
    echo "FAIL $name: output lacks: $needle"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1)); return
  fi
  echo "ok   $name"
}

# --- must be flagged (the Component declares the key without a default, or not at all) ---
run_case fail-message 1 'recipe.yaml:3: spec.t: key n in .infra: field + optional (declared by component/core/x/1.0.0/component.yaml without a default)' nodefault <<'Y'
  t: |
    {{- $n := optional .infra "n" 1 -}}
    {{- if lt $n 1 -}}{{- fail (printf "bad n %v" .infra.n) -}}{{- end -}}
Y
run_case if-condition 1 'spec.t: key n in .infra: field + optional' nodefault <<'Y'
  t: |
    {{- $s := optional .infra "n" "m" -}}
    {{- if .infra.n -}}x{{- end -}}
Y
run_case values-context 1 'key n in .values: field + optional' nodefault <<'Y'
  t: |
    {{ optional .values "n" "x" }}
    {{ .values.n }}
Y
run_case haskey 1 'key n in .infra: field + hasKey' nodefault <<'Y'
  t: |
    {{ if hasKey .infra "n" }}y{{ end }}
    {{ .infra.n }}
Y
run_case deeper-path 1 'key n in .infra' nodefault <<'Y'
  t: |
    {{ $c := optional .infra "n" dict }}
    {{ .infra.n.cpu }}
Y
run_case multiline-action 1 'key n in .infra' nodefault <<'Y'
  t: |
    {{- if not
       (optional .infra "n" "a") -}}
    {{- fail (printf "set %v"
       .infra.n) -}}
    {{- end -}}
Y
run_case root-dollar-in-range 1 'key n in .infra' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ range .items }}{{ $.infra.n }}{{ end }}
Y
run_case with-infra-bare-field 1 'key n in .infra' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ with .infra }}{{ .n }}{{ end }}
Y
run_case alias-field 1 'key n in .infra' nodefault <<'Y'
  t: |
    {{ $i := .infra }}
    {{ optional $i "n" 1 }}
    {{ $i.n }}
Y
run_case key-not-declared 1 'key n in .infra: field + optional (not declared in' none <<'Y'
  t: |
    {{ optional .infra "n" 1 }}{{ .infra.n }}
Y
run_case entity-not-resolved 1 'entity not resolved' absent <<'Y'
  t: |
    {{ optional .infra "n" 1 }}{{ .infra.n }}
Y
run_case non-empty-fallback-zero 1 'key n in .infra' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 0 }}{{ .infra.n }}
Y

# a library carries no implements, so no Component exempts it
dir="$WORK/library"; mkdir -p "$dir/mappinglibrary/l/1.0.0"
printf '%s\n' 'spec:' '  mappings:' '    M: |' '      {{ optional .infra "n" 1 }}' '      {{ .infra.n }}' > "$dir/mappinglibrary/l/1.0.0/library.yaml"
out="$("$CHECK" --catalog "$dir" 2>&1)"; rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -qF 'library.yaml:3: spec.mappings.M: key n in .infra'; then echo "ok   library-hit"; else echo "FAIL library-hit: exit $rc"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1)); fi

# --- must pass ---
run_case declared-default-exempts 0 'no template names' default <<'Y'
  t: |
    {{ optional .infra "n" 1 }}{{ .infra.n }}
Y
run_case optional-only 0 'no template names' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ optional .infra "n" 1 }}
Y
run_case field-only 0 'no template names' nodefault <<'Y'
  t: |
    {{ .infra.n }}
    {{ .infra.n }}
Y
run_case comment-only 0 'no template names' nodefault <<'Y'
  # .infra.n is named here in a YAML comment
  t: |
    {{/* the leaf .infra.n is read through optional only */}}
    {{ optional .infra "n" 1 }}
    # a rendered comment line naming .infra.n outside an action
Y
run_case different-keys 0 'no template names' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ .infra.m }}
Y
run_case different-contexts 0 'no template names' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ .values.n }}
Y
run_case string-literal-not-a-reference 0 'no template names' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ fail "set .infra.n in the Release" }}
Y
run_case range-body-is-not-root 0 'no template names' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ range .items }}{{ .infra.n }}{{ end }}
Y
run_case with-other-body-is-not-root 0 'no template names' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ with .metadata }}{{ .infra.n }}{{ end }}
Y
run_case range-operand-is-iterated 0 'no template names' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ range .infra.n }}{{ . }}{{ end }}
Y
run_case empty-fallback-unchanged 0 'no template names' nodefault <<'Y'
  t: |
    {{ if not (optional .infra "n" "") }}{{ fail "set it" }}{{ end }}
    {{ toJson .infra.n }}
Y
run_case default-pipe-unchanged 0 'no template names' nodefault <<'Y'
  t: |
    {{ .infra.n | default 80 }}
    {{ default 80 .infra.n }}
Y
run_case index-not-flagged 0 'no template names' nodefault <<'Y'
  t: |
    {{ index .infra "n" }}
    {{ .infra.n }}
Y
run_case assertion-surface-not-seeded 0 'no template names' nodefault <<'Y'
  assertions:
    a: |
      {{ optional .infra "n" 1 }}{{ .infra.n }}
Y
# the field and the safe read sit in different scalars: each renders on its own
run_case separate-templates 0 'no template names' nodefault <<'Y'
  a: |
    {{ optional .infra "n" 1 }}
  b: |
    {{ .infra.n }}
Y

# --- shapes deliberately not seen (documented in the script header) ---
run_case chain-not-followed 0 'no template names' nodefault <<'Y'
  t: |
    {{ optional .infra "n" 1 }}
    {{ (.infra).n }}
Y

# --- invocation and instrument ---
if "$CHECK" --help >/dev/null 2>&1; then echo "ok   help"; else echo "FAIL help"; fails=$((fails + 1)); fi
rc=0; "$CHECK" --catalog "$WORK/absent" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] && echo "ok   missing-catalog" || { echo "FAIL missing-catalog: exit $rc"; fails=$((fails + 1)); }
mkdir -p "$WORK/empty"; rc=0; "$CHECK" --catalog "$WORK/empty" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] && echo "ok   empty-walk" || { echo "FAIL empty-walk: exit $rc"; fails=$((fails + 1)); }
rc=0; "$CHECK" --bogus >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] && echo "ok   unknown-argument" || { echo "FAIL unknown-argument: exit $rc"; fails=$((fails + 1)); }

# --list reports a hit and exits 0
out="$("$CHECK" --catalog "$WORK/fail-message" --list 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -qF 'recipe.yaml:3: spec.t: key n in .infra'; then echo "ok   list"; else echo "FAIL list: exit $rc"; fails=$((fails + 1)); fi

# --- --staged judges the index, not the working tree ---
# staged_repo NAME — a scratch repository holding a copy of the check and an aggrega-catalog
# whose Recipe reads `n` both ways against a Component declaring it without a default.
staged_repo() {
  local d="$WORK/$1"
  mkdir -p "$d/scripts" && cp "$CHECK" "$d/scripts/"
  mkdir -p "$d/aggrega-catalog/recipe/t/r/1.0.0"
  component "$d/aggrega-catalog" nodefault
  printf '%s\n' 'spec:' '  implements: core/x:1.0.0' '  t: |' '    {{ optional .infra "n" 1 }}{{ .infra.n }}' > "$d/aggrega-catalog/recipe/t/r/1.0.0/recipe.yaml"
  git -C "$d" init -q && git -C "$d" add aggrega-catalog
  printf '%s' "$d"
}
staged_case() {
  local name="$1" want="$2" needle="$3" d out rc
  d="$WORK/$name"
  out="$("$d/scripts/check-catalog-leaf-reads.sh" --staged 2>&1)"; rc=$?
  if [ "$rc" -ne "$want" ] || { [ -n "$needle" ] && ! printf '%s' "$out" | grep -qF -- "$needle"; }; then
    echo "FAIL $name: exit $rc, wanted $want (needle: $needle)"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1)); return
  fi
  echo "ok   $name"
}
staged_repo staged-hit >/dev/null
# the working tree is fixed after staging; the index still carries the hit
printf '%s\n' 'spec:' '  implements: core/x:1.0.0' '  t: |' '    {{ optional .infra "n" 1 }}' > "$WORK/staged-hit/aggrega-catalog/recipe/t/r/1.0.0/recipe.yaml"
staged_case staged-hit 1 'recipe/t/r/1.0.0/recipe.yaml:3: spec.t: key n in .infra: field + optional'
staged_repo staged-index-clean >/dev/null
printf '%s\n' 'spec:' '  implements: core/x:1.0.0' '  t: |' '    {{ optional .infra "n" 1 }}' > "$WORK/staged-index-clean/aggrega-catalog/recipe/t/r/1.0.0/recipe.yaml"
git -C "$WORK/staged-index-clean" add aggrega-catalog
# the working tree is broken after staging; the index is clean
printf '%s\n' 'spec:' '  implements: core/x:1.0.0' '  t: |' '    {{ optional .infra "n" 1 }}{{ .infra.n }}' > "$WORK/staged-index-clean/aggrega-catalog/recipe/t/r/1.0.0/recipe.yaml"
staged_case staged-index-clean 0 'no template names'
# a staged deletion is judged as the index stands: the Component a Recipe implements is gone
staged_repo staged-deletion >/dev/null
git -C "$WORK/staged-deletion" rm -q --cached aggrega-catalog/component/core/x/1.0.0/component.yaml
staged_case staged-deletion 1 'entity not resolved'
rc=0; "$CHECK" --staged --catalog "$WORK" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] && echo "ok   staged-with-catalog" || { echo "FAIL staged-with-catalog: exit $rc"; fails=$((fails + 1)); }

if [ "$fails" -gt 0 ]; then echo "$fails case(s) failed"; exit 1; fi
echo "all cases passed"
