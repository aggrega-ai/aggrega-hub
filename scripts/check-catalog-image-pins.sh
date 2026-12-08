#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# scripts/check-catalog-image-pins.sh — refuse a catalog entity that fetches software at a
# version it does not name: a container image on the `latest` tag, or a `pip install` of a
# package with no `==` version.
#
# THE MECHANISM THIS HOLDS. An image reference or an install command a Recipe or Component
# carries is resolved by the runtime each time it starts, not by the compiler. A `latest`
# tag, or a package named without a version, resolves to whatever the registry or the
# package index serves that day, so the same rendered artifact can run different software
# from one start to the next, and a release of the product that renames a command can
# break a Recipe that has not changed. The catalog pins what it fetches: an image
# reference carries a tag other than `latest`, and every package a `pip install` names
# carries `==`.
#
# WHOSE RULE THIS IS. A convention of THIS project's catalog, enforced over the catalog this
# project authors. The compiler reads an image reference and a command as written and
# polices neither.
#
# WHAT IT READS. Every YAML file under the catalog, line by line, comment lines aside:
#   - an image reference ending in `:latest`, whether on an `image:` line or inside a
#     template or a command line;
#   - a `default:` whose value is `latest`, the shape of a version knob whose default
#     follows the registry;
#   - a `pip install`, `pip3 install` or `python -m pip install` whose package list holds a
#     token without `==`, `===` or `@` (the options that take a value, such as `-r` and
#     `--index-url`, are skipped with their value). The list ends at `&&`, `||`, `;`, `|`
#     or the closing quote of the command.
#
# WHAT IT DOES NOT SEE. Installers other than pip (apt, apk, npm, go install), a package
# list spread over several lines, an image tag built from a template that resolves to
# `latest`, and a command held in a file the catalog does not carry. A green run means no
# line the shapes above name is unpinned, and nothing more.
#
# PUBLISHED VERSIONS ARE FINAL. A version the publish marker (PUBLISH_MARKER_TAG in
# scripts/lib/published-branch.sh) names as published cannot change, so its files are not
# judged: the set is read from the marker's tree, never typed, and a file the marker's
# tree holds at the same path is skipped. A new version directory is judged in full. With
# no readable marker nothing is judged, because the check cannot tell a published version
# from a new one.
#
# THE CHECK PROVES ITS INSTRUMENT FIRST: it scans a planted unpinned line that must be
# reported and a pinned one that must not, and refuses to run if either verdict is wrong.
#
# Exit codes: 0 = every judged line is pinned, 1 = at least one is not (each named by file
# and line), 2 = invocation or instrument error, or no verdict.
set -euo pipefail
export LC_ALL=C

me="$(basename -- "$0")"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
CATALOG="$ROOT/aggrega-catalog"
# shellcheck source=scripts/lib/published-branch.sh
. "$HERE/lib/published-branch.sh"

usage() {
  cat <<USAGE
usage: scripts/$me [--catalog DIR | --staged]

Refuse a catalog file that names a container image on the \`latest\` tag, a default of
\`latest\`, or a \`pip install\` of a package without \`==\`. Files a version directory the
publish marker ($PUBLISH_MARKER_TAG) already holds are final and are not judged.
READ-ONLY, text only. A convention of this catalog, never a rule of the compiler.

  --catalog DIR   judge another tree (a scratch copy or clone); the default is
                  aggrega-catalog in this repository's working tree. The marker is
                  read from the git repository that holds DIR
  --staged        judge aggrega-catalog as the index holds it, the content a commit
                  would carry, not the working tree; not with --catalog
  --help          this text

Output: per refusal, "file:line: reason". Exit: 0 clean · 1 a refusal · 2 no verdict
(the catalog missing or empty, no readable marker, the instrument self-test failed).
USAGE
}

STAGED=0
CATALOG_GIVEN=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --catalog)
      [ $# -ge 2 ] || { echo "$me: --catalog needs a directory" >&2; exit 2; }
      CATALOG="$2"; CATALOG_GIVEN=1; shift 2 ;;
    --staged) STAGED=1; shift ;;
    *) echo "$me: unknown argument: $1 (see --help)" >&2; exit 2 ;;
  esac
done
[ "$STAGED" -eq 0 ] || [ "$CATALOG_GIVEN" -eq 0 ] || { echo "$me: --staged and --catalog exclude each other" >&2; exit 2; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

REPO="$ROOT"
if [ "$STAGED" -eq 1 ]; then
  mkdir "$TMP/staged"
  (cd "$ROOT" && git ls-files -z --cached -- aggrega-catalog | git checkout-index -z --stdin --prefix="$TMP/staged/") || {
    echo "catalog image pins: git cannot write the staged catalog out; no verdict." >&2
    exit 2
  }
  CATALOG="$TMP/staged/aggrega-catalog"
elif [ "$CATALOG_GIVEN" -eq 1 ]; then
  REPO="$(git -C "$CATALOG" rev-parse --show-toplevel 2>/dev/null || true)"
fi
[ -d "$CATALOG" ] || {
  echo "catalog image pins: no catalog directory at $CATALOG" >&2
  echo "  refusing to report a clean catalog without having read any." >&2
  exit 2
}
CATALOG="$(cd "$CATALOG" && pwd)"

# scan — reads "file<TAB>text" lines are not used; awk reads each file and prints
# "line<TAB>reason" for each unpinned fetch.
scan() {
  awk '
    function pipcheck(rest,    n, i, t, skip, bad, parts) {
      # cut the package list at the first command separator or closing quote
      sub(/(&&|\|\||;|\|).*/, "", rest)
      sub(/"[[:space:]]*(,.*)?$/, "", rest)
      n = split(rest, parts, /[[:space:]]+/)
      skip = 0; bad = ""
      for (i = 1; i <= n; i++) {
        t = parts[i]
        gsub(/^[\x27"]+|[\x27"),]+$/, "", t)
        if (t == "") continue
        if (skip) { skip = 0; continue }
        if (t ~ /^(-r|-c|-e|-i|-f|-t|--requirement|--constraint|--editable|--index-url|--extra-index-url|--find-links|--target|--prefix|--root|--cache-dir|--platform|--python-version|--implementation|--abi|--trusted-host)$/) { skip = 1; continue }
        if (t ~ /^-/) continue
        if (t ~ /(===?|@)/) continue
        bad = bad (bad == "" ? "" : " ") t
      }
      return bad
    }
    {
      line = $0
      if (line ~ /^[[:space:]]*#/) next
      if (line ~ /[A-Za-z0-9_.\/-]:latest([^A-Za-z0-9_.-]|$)/) {
        print FNR "\tan image reference on the latest tag"
      }
      if (line ~ /^[[:space:]]*(-[[:space:]]+)?default:[[:space:]]*[\x27"]?latest[\x27"]?[[:space:]]*$/) {
        print FNR "\ta default of latest"
      }
      if (match(line, /(pip3?|-m[[:space:]]+pip)[[:space:]]+install[[:space:]]/)) {
        rest = substr(line, RSTART + RLENGTH)
        bad = pipcheck(rest)
        if (bad != "") print FNR "\tpip install of an unpinned package: " bad
      }
    }' "$@"
}

# The instrument is exercised before it is trusted.
printf '%s\n' '    run: "pip install foo"' '    image: "x/y:latest"' > "$TMP/pos.yaml"
printf '%s\n' '    run: "pip install foo==1.0 && go"' '    image: "x/y:1.2"' '    # pip install foo and :latest' > "$TMP/neg.yaml"
[ "$(scan "$TMP/pos.yaml" | wc -l)" -eq 2 ] && [ -z "$(scan "$TMP/neg.yaml")" ] || {
  echo "catalog image pins: the instrument self-test failed (a planted unpinned line was not reported," >&2
  echo "  or a pinned one was reported). Refusing to give a verdict." >&2
  exit 2
}

find "$CATALOG" -type f \( -name '*.yaml' -o -name '*.yml' \) -print0 | sort -z > "$TMP/all.z"
[ -s "$TMP/all.z" ] || {
  echo "catalog image pins: no YAML file under $CATALOG" >&2
  echo "  refusing to report a clean catalog when the walk matched nothing." >&2
  exit 2
}

# The published set: every path the marker's tree holds under the catalog directory.
[ -n "$REPO" ] && published_marker_read "$REPO" >/dev/null || {
  echo "catalog image pins: no readable $PUBLISH_MARKER_TAG tag; no verdict (fetch the tag: without it a published version cannot be told from a new one)." >&2
  exit 2
}
catrel="aggrega-catalog"
if [ "$STAGED" -eq 0 ]; then
  top="$(cd "$REPO" && pwd -P)"
  catrel="${CATALOG#"$top"/}"
fi
git -C "$REPO" ls-tree -r --name-only "refs/tags/$PUBLISH_MARKER_TAG" -- "$catrel" | sort > "$TMP/published.txt"

walked=0
skipped=0
refused=0
: > "$TMP/out.txt"
while IFS= read -r -d '' f; do
  rel="${f#"$(cd "$REPO" && pwd -P)"/}"
  [ "$STAGED" -eq 0 ] || rel="${f#"$TMP/staged/"}"
  if grep -qxF -- "$rel" "$TMP/published.txt"; then
    skipped=$((skipped + 1))
    continue
  fi
  walked=$((walked + 1))
  while IFS=$'\t' read -r line reason; do
    [ -n "$line" ] || continue
    printf '%s:%s: %s\n' "${f#"$CATALOG"/}" "$line" "$reason" >> "$TMP/out.txt"
    refused=$((refused + 1))
  done < <(scan "$f")
done < "$TMP/all.z"

if [ "$refused" -gt 0 ]; then
  sed 's/^/catalog image pins: /' "$TMP/out.txt" >&2
  {
    echo "catalog image pins: $refused unpinned fetch(es). Name the version: an image tag other than latest,"
    echo "  and == on every package a pip install names. A published version cannot change, so the fix goes"
    echo "  into a new version directory."
  } >&2
  exit 1
fi
echo "catalog image pins: $walked files checked, $skipped grandfathered (their version directory is published); no image on latest and no unpinned pip install"
exit 0
