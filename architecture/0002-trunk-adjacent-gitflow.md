# ADR 0002: Trunk-adjacent GitFlow variant, not pure trunk-based development

**Status**: Accepted

## Context

Trunk-based development (short-lived feature branches, merge directly to
`main`, feature-flag anything not ready for production) is the more common
recommendation in modern DevOps practice, and generally correlates with
better DORA metrics (see `docs/dora-metrics.md`). This platform instead
uses a GitFlow-style branching model with `develop`, `release/*`, and
`hotfix/*` branches (`docs/branch-strategy.md`).

## Decision

Use `develop` (integration branch) → `release/*` (stabilization branch,
one per release) → `main` (Production-only, tag-gated), with `hotfix/*`
branching from `main` directly, as documented in `docs/branch-strategy.md`.

## Consequences

**Why not trunk-based**: the platform's environment chain — Development →
QA → UAT → Staging → Production, each requiring a *different kind* of
verification (automated tests, then human QA, then business sign-off, then
load/chaos testing, then a Change Advisory Board) — needs a way to express
"what is currently sitting in each environment" that survives across days
or weeks, since UAT sign-off and Staging's load-testing window don't
complete in the same day a commit lands. A single trunk with feature flags
can express *what code exists*, but not cleanly "this specific set of
commits is what UAT approved, and that's what's promoted to Staging" —
which is exactly what a `release/*` branch's own commit history and merge
record provide for free.

**Cost accepted**: longer-lived branches than trunk-based development
recommends, and the operational overhead of back-merging (`release/*` →
`develop`, `main` → `develop`) to avoid losing stabilization-period fixes.
`docs/branch-strategy.md`'s merge strategy section is explicit about
requiring these back-merges as merge commits (not squashed) specifically
to keep this overhead from silently causing regressions on the next
`develop` cut.

**What's preserved from trunk-based practice**: `feature/*` and `bugfix/*`
branches are still short-lived and squash-merged to `develop` quickly
(`docs/branch-strategy.md`'s developer workflow) — the GitFlow-style
structure applies only to the release/stabilization/hotfix layer, not to
day-to-day feature development, which stays as close to trunk-based as the
environment chain allows.
