#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# scripts/check-catalog-leaf-reads.sh — refuse a catalog template that names a leaf
# of `.infra` or `.values` as a field AND reads the same leaf through `optional` or
# `hasKey`, when the Component the template renders for can omit that leaf.
#
# THE MECHANISM THIS HOLDS. Before a value template runs, the engine finds every
# static reference the template makes to a leaf of its context (a field such as
# `.infra.replicas`, however it is spelled, even inside a `fail (printf ...)` on a
# branch that never runs) and inserts an empty string at that leaf wherever the
# context holds no such key (aggrega-cli internal/gotmpl/roots.go, SeedAbsentLeafKeys,
# called from internal/compiler/renderer/template.go for the missingkey=zero policy
# only). The key is then PRESENT, so the reads that test
# presence answer differently for a Component that omits it:
#   - `optional .infra "k" fallback` returns "" instead of the fallback
#     (internal/gotmpl/funcmap.go, optional: it returns the value when the key is
#     present);
#   - `hasKey .infra "k"` answers true instead of false (Sprig's hasKey is a map
#     lookup; not re-read here).
# Reads the seeding leaves alone, so this check does not flag them:
#   - `default` over the field or over `optional`'s result: "" is as empty as the
#     unset value, which roots.go states for its `default` and `if` readers;
#   - `index .infra "k"` halts on an absent key (internal/gotmpl/index.go,
#     strictIndex) and returns "" once seeded: a halt is lost rather than a value
#     changed, and a guard before it is a hasKey, which is flagged.
#   - `optional .infra "k" ""` returns "" either way, so an empty-string fallback is
#     not flagged.
# A template that reads `k` both ways therefore renders for a Component that omits
# `k` with the safe read's fallback replaced by "". Reading the key one way per
# template (only through `optional`, or only as a field) keeps the answers equal.
#
# WHAT IS A TEMPLATE. One YAML string scalar holding "{{": a Recipe, Feature Recipe,
# Component, library or Plugin text field, each rendered on its own. A scalar under an
# `assertions` key is rendered with missingkey=error (renderer/assertions.go) and is
# never seeded, so it is not scanned. The file is parsed with yq; the scalar is then
# read as text.
#
# THE EXEMPTION. A hit is dropped when the entity the Recipe implements (its
# `implements: <ref>:<version>`, resolved to component/<ref>/<version>/component.yaml
# or feature/<ref>/<version>/feature.yaml) declares the key under
# spec.schema.<infra|values>.properties.<key> with a `default`: the key is then
# always present, so seeding inserts nothing. A hit in a library, or one whose entity
# cannot be resolved, is reported without exemption, because the importing Recipes
# are not followed.
#
# WHOSE RULE THIS IS. A convention of THIS project's catalog, enforced over the
# catalog this project authors. The compiler reads a template as written and polices
# no spelling.
#
# WHAT IT CANNOT DO — STATED SO NO GREEN IS MISTAKEN FOR MORE.
# It is a deliberate text approximation of the engine's reference walk
#    (internal/gotmpl/roots.go, CollectRootRefs), not a second implementation of it;
#    the two can drift, and the engine decides. What it follows: root-anchored fields
#    (`.infra.k`, `$.infra.k`), the dot rebinding of `with .infra` / `with .values`
#    (a bare `.k` there), a dot made unknown by `range` or any other `with` (a `.infra.k`
#    there is not a root reference), variables bound to `.infra`/`.values` (`$i := .infra`,
#    then `$i.k` and `optional $i "k"`; one scope for the whole scalar), a range
#    operand (iterated, so never seeded), string literals (not references).
#    What it does not: `(.infra).k` chains, a variable bound through a function,
#    `template` calls and `define` bodies, templates composed across scalars.
# - It does not read the Components a library's importers declare.
# - Only the default of a schema property counts as declared; a property reached
#   through a schema library reference is not followed, and is reported as a hit.
# - The unit is the scalar's start line, since a folded scalar's lines do not map back.
#
# THE CHECK PROVES ITS INSTRUMENT FIRST: it scans a planted scalar that must be
# reported and one that must not, and refuses to run if either verdict is wrong.
#
# Exit codes: 0 = no template reads a key both ways against a Component that can omit
# it, 1 = at least one does (each named by file, line, scalar path and key), 2 =
# invocation or instrument error.
set -euo pipefail

me="$(basename -- "$0")"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CATALOG="$ROOT/aggrega-catalog"

usage() {
  cat <<USAGE
usage: scripts/$me [--catalog DIR | --staged] [--list]

Refuse every catalog template (one YAML string scalar holding "{{") that names
\`.infra.<k>\` or \`.values.<k>\` as a field while it also reads <k> through
\`optional\` or \`hasKey\`, unless the entity the Recipe implements declares <k> with a
default. The engine inserts an empty string at every leaf a template names that the
context lacks, so \`optional\` then returns "" instead of its fallback and \`hasKey\`
answers true. READ-ONLY, text only (yq and perl). A convention of this catalog,
never a rule of the compiler.

  --catalog DIR   scan another tree (a scratch copy or clone); the default is
                  aggrega-catalog in this repository's working tree
  --staged        scan aggrega-catalog as the index holds it, the content a commit
                  would carry, not the working tree; not with --catalog
  --list          also print every hit before the verdict, exit 0 (survey mode)
  --help          this text

Not scanned: scalars under an \`assertions\` key (missingkey=error, never seeded).
Not followed: a library's importers, schema library references, (.infra).k chains,
template calls and define bodies. The header of this script states the mechanism
with its engine references and every shape left out.

Output: per hit, "file:line: path: key <k> in .infra|.values: field + optional|hasKey
(declared by <entity> without a default | entity not resolved)". Exit: 0 clean ·
1 a hit · 2 no verdict (catalog missing or empty walk, yq or perl absent, the
instrument self-test failed, a file does not parse).
USAGE
}

LIST=0
STAGED=0
CATALOG_GIVEN=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --catalog)
      [ $# -ge 2 ] || { echo "$me: --catalog needs a directory" >&2; exit 2; }
      CATALOG="$2"; CATALOG_GIVEN=1; shift 2 ;;
    --staged) STAGED=1; shift ;;
    --list) LIST=1; shift ;;
    *) echo "$me: unknown argument: $1 (see --help)" >&2; exit 2 ;;
  esac
done

[ "$STAGED" -eq 0 ] || [ "$CATALOG_GIVEN" -eq 0 ] || { echo "$me: --staged and --catalog exclude each other" >&2; exit 2; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

command -v perl >/dev/null 2>&1 || { echo "catalog leaf reads: perl is not on PATH; no verdict." >&2; exit 2; }
command -v yq >/dev/null 2>&1 || { echo "catalog leaf reads: yq is not on PATH; no verdict." >&2; exit 2; }
if [ "$STAGED" -eq 1 ]; then
  # Writes every path of aggrega-catalog the index holds into a scratch directory
  # (git checkout-index with a prefix touches no working-tree file), so a deletion
  # the commit stages is judged as the index stands.
  mkdir "$TMP/staged"
  (cd "$ROOT" && git ls-files -z --cached -- aggrega-catalog | git checkout-index -z --stdin --prefix="$TMP/staged/") || {
    echo "catalog leaf reads: git cannot write the staged catalog out; no verdict." >&2
    exit 2
  }
  CATALOG="$TMP/staged/aggrega-catalog"
fi
[ -d "$CATALOG" ] || {
  echo "catalog leaf reads: no catalog directory at $CATALOG" >&2
  echo "  refusing to report a clean catalog without having read any." >&2
  exit 2
}
CATALOG="$(cd "$CATALOG" && pwd)"

# scan_json — reads yq's JSON rows ({f, s:[{p,l,t}]}) on stdin and prints one line per
# raw hit: file, line, scalar path, context, key, safe-read kind.
scan_json() {
  perl -MJSON::PP -e '
    my $js = JSON::PP->new;
    sub mask { my $s = shift; $s =~ s/"(?:\\.|[^"\\])*"/" " x length($&)/ge; $s =~ s/`[^`]*`/" " x length($&)/ge; $s }
    sub strictctx { my ($p, $al) = @_;
      $p =~ s/^\s*(?:\$\w+\s*:?=\s*)//;
      $p =~ s/^\s*\(\s*(.*?)\s*\)\s*$/$1/;
      return $1 if $p =~ /^\$?\.(infra|values)$/;
      return $al->{$1} if $p =~ /^(\$\w+)$/ && $al->{$1};
      return undef }
    sub scalar_hits { my ($t, $f, $line, $path) = @_;
      my (%field, %safe, %alias, @stack);
      my $dot = "root";
      while ($t =~ /\{\{-?\s*(.*?)\s*-?\}\}/sg) {
        my $raw = $1;
        next if $raw =~ /^\/\*/;
        my $b = mask($raw);
        my ($kw, $rest) = $b =~ /^(if|else|end|with|range|define|block|template)\b\s*(.*)$/s ? ($1, $2) : ("", $b);
        my ($rawrest) = $raw =~ /^\w+\b\s*(.*)$/s if $kw;
        $rawrest = $raw unless $kw;
        if ($kw eq "end") { $dot = pop(@stack) // "root"; next }
        if ($kw eq "else") {
          $dot = $stack[-1] // "root" if @stack;
          next unless $rest =~ /^(if|with)\b\s*(.*)$/s;
          ($kw, $rest) = ($1, $2);
          ($rawrest) = $raw =~ /^else\s+\w+\b\s*(.*)$/s;
          pop @stack;
        }
        my $iterated = $kw eq "range";
        my $d = $dot;
        # safe reads: unmasked text carries the quoted key
        my $rb = $rawrest // $raw;
        my $ctxre = qr/(?:\$?\.(infra|values)|(\$\w+)|(\.))/;
        while ($rb =~ /\b(optional|hasKey)\s+\(?\s*(?:\$\.(infra|values)|(?<![\w\$])\.(infra|values)|(\$\w+)|(?<![\w\$.])(\.))\s*\)?\s+"([A-Za-z_]\w*)"(\s+""(?=[\s)}]|$))?/g) {
          my ($fn, $a, $b2, $v, $dt, $k, $emptyfb) = ($1, $2, $3, $4, $5, $6, $7);
          next if $fn eq "optional" && defined $emptyfb;
          my $c;
          if (defined $a) { $c = $a }
          elsif (defined $b2) { $c = $b2 if $d eq "root" }
          elsif (defined $v) { $c = $alias{$v} }
          elsif (defined $dt) { $c = $1 if $d =~ /^ctx:(\w+)$/ }
          next unless defined $c;
          $safe{"$c\t$k"} //= $fn;
        }
        # fields
        unless ($iterated) {
          while ($rest =~ /(?<![\w.\$\)\]])\$\.(infra|values)\.([A-Za-z_]\w*)/g) { $field{"$1\t$2"} = 1 }
          if ($d eq "root") {
            while ($rest =~ /(?<![\w.\$\)\]])\.(infra|values)\.([A-Za-z_]\w*)/g) { $field{"$1\t$2"} = 1 }
          } elsif ($d =~ /^ctx:(\w+)$/) {
            my $c = $1;
            while ($rest =~ /(?<![\w.\$\)\]])\.([A-Za-z_]\w*)/g) { $field{"$c\t$1"} = 1 }
          }
          while ($rest =~ /(\$\w+)\.([A-Za-z_]\w*)/g) { $field{"$alias{$1}\t$2"} = 1 if $alias{$1} }
        }
        # variable bindings and new frames
        if ($rest =~ /^\s*(\$\w+)\s*:?=\s*(.*)$/s && !$kw) {
          my ($v, $p) = ($1, $2);
          my $c = strictctx($p, \%alias); if (defined $c) { $alias{$v} = $c } else { delete $alias{$v} }
        }
        if ($kw =~ /^(if|with|range|define|block)$/) {
          push @stack, $dot;
          my $newdot = $dot;
          if ($kw eq "range" || $kw eq "define" || $kw eq "block") { $newdot = "unknown" }
          elsif ($kw eq "with") {
            my $c = strictctx($rest, \%alias);
            $newdot = (defined $c && ($dot eq "root" || $rest =~ /^\s*\$/)) ? "ctx:$c" : "unknown";
            if (defined $c && $rest =~ /^\s*(\$\w+)\s*:?=/) { $alias{$1} = $c }
          }
          $dot = $newdot;
        }
      }
      for my $k (sort keys %field) {
        next unless exists $safe{$k};
        print join("\t", $f, $line, $path, $k, $safe{$k}), "\n";
      }
    }
    while (<STDIN>) {
      next unless /\S/;
      my $d = $js->decode($_);
      for my $s (@{ $d->{s} }) {
        next if $s->{p} =~ /(?:^|\.)assertions(?:\.|$)/;
        scalar_hits($s->{t}, $d->{f}, $s->{l}, $s->{p});
      }
    }'
}

# rows FILE... — yq rows for every string scalar holding "{{": one JSON line per file.
rows() {
  yq -o=json -I=0 '{"f": filename, "s": [.. | select(tag == "!!str" and test("\{\{")) | {"p": (path | join(".")), "l": line, "t": .}]}' "$@"
}

# The instrument is exercised before it is trusted.
cat > "$TMP/pos.yaml" <<'Y'
spec:
  t: |
    {{ optional .infra "n" 1 }}
    {{ if .infra.n }}{{ fail (printf "%v" .infra.n) }}{{ end }}
Y
cat > "$TMP/neg.yaml" <<'Y'
spec:
  assertions:
    a: |
      {{ optional .infra "n" 1 }}{{ .infra.n }}
  t: |
    {{ optional .infra "n" 1 }}
    {{ range .items }}{{ .infra.n }}{{ end }} {{ "set .infra.n" }}
Y
[ "$(rows "$TMP/pos.yaml" | scan_json | wc -l)" -eq 1 ] && [ -z "$(rows "$TMP/neg.yaml" | scan_json)" ] || {
  echo "catalog leaf reads: the instrument self-test failed (a planted field-plus-optional template" >&2
  echo "  was not reported once, or a clean one was reported). Refusing to give a verdict." >&2
  exit 2
}

find "$CATALOG" -type f \( -name '*.yaml' -o -name '*.yml' \) -print0 | sort -z > "$TMP/all.z"
[ -s "$TMP/all.z" ] || {
  echo "catalog leaf reads: no YAML file under $CATALOG" >&2
  echo "  refusing to report a clean catalog when the walk matched nothing." >&2
  exit 2
}
# Files that do not parse as YAML (chart templates) hold no entity; each is read alone so
# one such file does not end the walk.
: > "$TMP/rows.jsonl"
while IFS= read -r -d '' f; do
  grep -qF '{{' "$f" || continue
  if out="$(rows "$f" 2>/dev/null)"; then printf '%s\n' "$out" >> "$TMP/rows.jsonl"; fi
done < "$TMP/all.z"
[ -s "$TMP/rows.jsonl" ] || {
  echo "catalog leaf reads: no YAML file under $CATALOG holds a template action; no verdict." >&2
  exit 2
}
walked="$(grep -c . "$TMP/rows.jsonl")"
scan_json < "$TMP/rows.jsonl" > "$TMP/raw.tsv"

# declared_default FILE CTX KEY — success when the entity FILE's Recipe implements declares
# the key with a default; prints the entity's reference.
entity_of() {
  local f="$1" ref ver base
  ref="$(yq -r '.spec.implements // ""' "$f" 2>/dev/null || true)"
  [ -n "$ref" ] && [ "$ref" != "null" ] || return 1
  case "$ref" in *:*) ver="${ref##*:}"; base="${ref%:*}" ;; *) return 1 ;; esac
  for cand in "$CATALOG/component/$base/$ver/component.yaml" "$CATALOG/feature/$base/$ver/feature.yaml"; do
    [ -f "$cand" ] && { printf '%s\n' "$cand"; return 0; }
  done
  return 1
}

hits=0
: > "$TMP/hits.txt"
while IFS=$'\t' read -r path line spath ctx key kind; do
  [ -n "$path" ] || continue
  rel="${path#"$CATALOG"/}"
  note="entity not resolved"
  if ent="$(entity_of "$path")"; then
    has="$(yq -r ".spec.schema.$ctx.properties.\"$key\" | (if tag == \"!!map\" then has(\"default\") else \"missing\" end)" "$ent" 2>/dev/null || echo missing)"
    if [ "$has" = "true" ]; then continue; fi
    note="declared by ${ent#"$CATALOG"/} without a default"
    [ "$has" != "missing" ] || note="not declared in ${ent#"$CATALOG"/} (or declared through a reference)"
  fi
  hits=$((hits + 1))
  printf '%s:%s: %s: key %s in .%s: field + %s (%s)\n' "$rel" "$line" "$spath" "$key" "$ctx" "$kind" "$note" >> "$TMP/hits.txt"
done < "$TMP/raw.tsv"

if [ "$LIST" -eq 1 ]; then
  cat "$TMP/hits.txt"
  echo "catalog leaf reads: $hits hit(s) in $walked file(s) holding templates"
  exit 0
fi
if [ "$hits" -gt 0 ]; then
  sed 's/^/catalog leaf reads: /' "$TMP/hits.txt" >&2
  {
    echo "catalog leaf reads: $hits template(s) name a leaf as a field and also read it through optional or hasKey,"
    echo "  for a Component that can omit it. The engine inserts an empty string at the named leaf,"
    echo "  so optional returns \"\" instead of its fallback and hasKey answers true. Read the key"
    echo "  only through \`optional\` in that template, or declare it with a default in the schema."
  } >&2
  exit 1
fi
echo "catalog leaf reads: $walked files holding templates checked, no template names a .infra/.values leaf as a field and also reads it through optional or hasKey against a Component that can omit it"
exit 0
