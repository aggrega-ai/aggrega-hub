# scripts/vendor-validate-compose.py — hold a rendered Docker Compose file to the
# Compose Specification's own JSON Schema, offline.
#
# USAGE
#   <python> -I scripts/vendor-validate-compose.py SCHEMA FILE...
#
#   SCHEMA  compose-spec.json of compose-spec/compose-spec at the commit
#           scripts/vendor-validators.json pins, as scripts/vendor-validate.sh
#           --prime unpacks it into the cache. vendor-validate.sh runs this
#           check with the cache's Python, which holds the pinned jsonschema and
#           PyYAML, and names this file.
#   FILE    a Compose file, named by the path each finding's id carries: a path
#           relative to the directory the check runs in, and inside it, so no id
#           carries a machine's directory. An absolute path, or one leading out
#           of that directory, is a usage error.
#
# OUTPUT AND EXIT CODES
#   One line per finding: its id, a tab, the provenance the build stamped on the
#   service the finding lies in (<name>:<version>, - for none), a tab, and what
#   is wrong. The last line is "<N> finding(s)".
#     0  no finding
#     1  findings, each named
#     2  a usage error, or a FILE that cannot be read
#     3  no verdict: SCHEMA is missing or is not a JSON Schema; the message names
#        the command that primes the cache
#
# FINDING IDS
#   compose|<keyword>|<address>. The keyword is the JSON Schema keyword that
#   refused the value, or yaml for a file that is not a YAML mapping; the
#   address is <file path>/<the path to the value, joined with />, and, where the
#   keyword is additionalProperties, unevaluatedProperties or required, the property it names. No id
#   carries a line number.
#
# PROVENANCE
#   The build stamps each service it renders with the label aggrega.ai/recipe-uri,
#   <name>:<version>; a finding inside services/<name>/ takes that service's. A
#   finding elsewhere, or in a service with no such label, has none.

import json
import os
import re
import sys

ME = "vendor-validate-compose"
USAGE = "usage: <python> -I scripts/vendor-validate-compose.py SCHEMA FILE...  (see the header of this file)"
PROVENANCE = "aggrega.ai/recipe-uri"
URI = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*:[0-9][0-9A-Za-z.+-]*")
QUOTED = re.compile(r"'([^']+)'")


class NoVerdict(Exception):
    """The check cannot give a reading."""


def one_line(text):
    return " ".join(str(text).split())


def service_uri(doc, name):
    """The recipe-uri label of the service NAME of DOC, or None."""
    services = doc.get("services") if isinstance(doc, dict) else None
    service = services.get(name) if isinstance(services, dict) else None
    labels = service.get("labels") if isinstance(service, dict) else None
    value = None
    if isinstance(labels, dict):
        value = labels.get(PROVENANCE)
    elif isinstance(labels, list):
        for entry in labels:
            if isinstance(entry, str) and entry.startswith(PROVENANCE + "="):
                value = entry[len(PROVENANCE) + 1:]
    return value if isinstance(value, str) and URI.fullmatch(value) else None


def deepest(error):
    """The most specific error a failed oneOf or anyOf holds, else ERROR itself."""
    import jsonschema.exceptions
    if error.context:
        best = jsonschema.exceptions.best_match(error.context)
        if best is not None:
            return deepest(best)
    return error


def declared(schema, node, seen=None):
    """The property names and patterns NODE declares, through the references and
    combinators that compose it, as (names, patterns)."""
    seen = seen if seen is not None else set()
    names, patterns = set(), set()
    if not isinstance(node, dict):
        return names, patterns
    ref = node.get("$ref")
    if isinstance(ref, str) and ref.startswith("#/") and ref not in seen:
        seen.add(ref)
        target = schema
        for part in ref[2:].split("/"):
            target = target.get(part.replace("~1", "/").replace("~0", "~")) if isinstance(target, dict) else None
        n, p = declared(schema, target, seen)
        names |= n
        patterns |= p
    names |= set(node.get("properties", {}))
    patterns |= set(node.get("patternProperties", {}))
    for key in ("allOf", "anyOf", "oneOf"):
        for sub in node.get(key, []):
            n, p = declared(schema, sub, seen)
            names |= n
            patterns |= p
    for key in ("if", "then", "else"):
        n, p = declared(schema, node.get(key), seen)
        names |= n
        patterns |= p
    return names, patterns


def unknown(schema, error):
    """The properties an unevaluatedProperties error names that the schema it
    lies in does not declare. A schema that fails on one property leaves the
    others unevaluated, so the error names them too; those are declared, and
    their own findings stand for them."""
    names, patterns = declared(schema, error.schema)
    return [n for n in QUOTED.findall(error.message)
            if n not in names and not any(re.search(p, n) for p in patterns)]


def check(validator, doc, path):
    findings = []
    for error in validator.iter_errors(doc):
        where = list(error.absolute_path)
        detail = deepest(error)
        names = [None]
        if error.validator == "unevaluatedProperties":
            names = unknown(validator.schema, error)
            if not names:
                continue
        elif error.validator == "additionalProperties":
            names = QUOTED.findall(error.message) or [None]
        elif error.validator == "required":
            names = QUOTED.findall(error.message)[:1] or [None]
        prov = None
        if len(where) >= 2 and where[0] == "services":
            prov = service_uri(doc, str(where[1]))
        for name in names:
            address = "/".join([path] + [str(p) for p in where] + ([name] if name else []))
            message = one_line(error.message if detail is error else f"{error.message} ({detail.message})")
            findings.append((f"compose|{error.validator}|{address}", prov or "-", message))
    return findings


def main(argv):
    if argv and argv[0] in ("-h", "--help"):
        print(USAGE)
        return 0
    if len(argv) < 2:
        print(f"{ME}: {USAGE}", file=sys.stderr)
        return 2
    prime = os.path.join(os.path.dirname(os.path.abspath(__file__)), "vendor-validate.sh") + " --prime"
    schema_path, files = argv[0], argv[1:]
    for path in files:
        norm = os.path.normpath(path)
        if os.path.isabs(path) or norm == os.pardir or norm.startswith(os.pardir + os.sep):
            print(f"{ME}: the file {path} is named by an absolute path or one leading out of the directory "
                  "the check runs in, and each finding's id carries the path as named: name it relative to "
                  "that directory, from inside it", file=sys.stderr)
            return 2
    try:
        import jsonschema
        import yaml
        try:
            with open(schema_path, encoding="utf-8") as f:
                schema = json.load(f)
            jsonschema.Draft202012Validator.check_schema(schema)
        except (OSError, ValueError, jsonschema.SchemaError) as e:
            raise NoVerdict(f"the Compose Specification schema {schema_path} cannot be read as a JSON Schema ({e})")
        validator = jsonschema.Draft202012Validator(schema)
    except (ImportError, NoVerdict) as e:
        print(f"✗ {ME}: no verdict — {e}. Prime the cache (network, once): {prime}", file=sys.stderr)
        return 3
    findings = []
    for path in files:
        try:
            with open(path, encoding="utf-8") as f:
                doc = yaml.safe_load(f)
        except OSError as e:
            print(f"{ME}: {path} cannot be read ({e})", file=sys.stderr)
            return 2
        except yaml.YAMLError as e:
            findings.append((f"compose|yaml|{os.path.normpath(path)}", "-", one_line(f"not valid YAML: {e}")))
            continue
        if not isinstance(doc, dict):
            findings.append((f"compose|yaml|{os.path.normpath(path)}", "-", "not a YAML mapping"))
            continue
        findings += check(validator, doc, os.path.normpath(path))
    findings.sort()
    for ident, prov, message in findings:
        print(f"{ident}\t{prov}\t{message}")
    print(f"{len(findings)} finding(s)")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
