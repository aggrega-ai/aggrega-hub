# Contributing to the Aggrega catalog

Thank you for helping. This page says how a change to a catalog entity is versioned,
checked and proven, how to write its commit, and where to ask a question or report a
problem.

## What is different about a catalog change

The catalog is published to `hub.aggrega.ai`, and a Release pins the versions it
uses. For that reason a published version never changes:

- Every entity lives in a directory named for its version
  (`<kind>/<publisher-or-provider>/.../<name>/<version>/`), and the directory
  matches the entity's `metadata.version`. See
  [Per-version directory layout](docs/catalog-conventions-and-patches.md#per-version-directory-layout).
- A published version is final. A change to its content goes into a new version, in a
  new directory. `aggrega push` refuses changed content at a published version. See
  [A published version is final](docs/catalog-conventions-and-patches.md#a-published-version-is-final).
- How far the version moves (patch, minor or major) is set by what changed: a default
  that changes what an existing Release renders is a major version. See
  [Choosing a new version](docs/catalog-conventions-and-patches.md#choosing-a-new-version).
  `aggrega lint --pre-publish` classifies a change against the highest version
  published below it.
- A Component's new version takes new versions of the Recipes that realize the
  one before it, in the same change.
  [`scripts/check-component-recipes.sh`](scripts/check-component-recipes.sh) refuses
  a Component version that no Recipe realizes while the version below it has Recipes;
  its `--help` says what it reads and what it does not.

[Catalog conventions](docs/catalog-conventions-and-patches.md) is the reference for
naming, labels and YAML formatting; a new entity follows it.

## Validating an entity

Run `aggrega validate` on the entity file, or with no argument on the whole catalog:

```bash
aggrega validate aggrega-catalog/component/core/datastore/mariadb/1.0.0/component.yaml
```

`aggrega validate --help` lists the three scopes (the whole catalog, a Release's
closure, one entity file) and what each checks.

## Proving an entity

Validation shows an entity is well formed. To show it does what it says, build a
Release that uses it through the `aggrega` binary and read the output it renders.
A Release builds against a checkout of this repository when you list its
`aggrega-catalog/` directory under `workspace.catalog_dirs` in your
`.aggrega-config.yaml`.

## Checks

A pull request into `main` runs the jobs in
[`.github/workflows/checks.yml`](.github/workflows/checks.yml):

- `check-component-recipes.sh`, described above;
- `scripts/check-catalog-leaf-reads.sh`, which refuses a template that reads a
  leaf of `.infra` or `.values` as a field and also through `optional` or `hasKey`.

[`.github/workflows/full-checks.yml`](.github/workflows/full-checks.yml) runs
nightly, when `main` has moved. It builds the `aggrega` binary from the compiler's
`main` and builds Releases with it.

## Commits

One subject line, `type(scope): summary`, in the terms of the entity you changed, for
example:

```text
fix(catalog): keep the Dify server's encryption keys and uploads on a volume and admit 1000 connections, on Kubernetes and Docker Compose
docs(hub): the proof gate's validator list names the Compose Specification check and helm lint
```

The types in use are `feat`, `fix`, `docs`, `test`, `build` and `chore`. The scope is
`catalog` for entities and `hub` for the repository's scripts and workflows.

## Questions

Ask in [Discussions, Q&A](https://github.com/aggrega-ai/aggrega-hub/discussions/categories/q-a).

## Reporting a problem

Open an issue with the [bug report form](https://github.com/aggrega-ai/aggrega-hub/issues/new?template=bug_report.yml),
naming the entity as `name:version`. To ask for a product the catalog does not
cover, use the [feature request form](https://github.com/aggrega-ai/aggrega-hub/issues/new?template=feature_request.yml).

Report a vulnerability through the
[security policy](https://github.com/aggrega-ai/aggrega-hub/security/policy), not in
a public issue.

## License

The catalog is released under the Apache License, Version 2.0 ([`LICENSE`](LICENSE)).
Section 5 of that license says:

> 5. Submission of Contributions. Unless You explicitly state otherwise,
>    any Contribution intentionally submitted for inclusion in the Work
>    by You to the Licensor shall be under the terms and conditions of
>    this License, without any additional terms or conditions.
>    Notwithstanding the above, nothing herein shall supersede or modify
>    the terms of any separate license agreement you may have executed
>    with Licensor regarding such Contributions.
