# Code Universe - Coding Agent Rules

## Product / stack
Build Code Universe v1.0 exactly as specified in the design document.
Ruby 3.4.13, Rails 8.1.4.1, PostgreSQL, Solid Queue,
Hotwire/Stimulus, esbuild, 3d-force-graph/Three.js.
Python 3.12 + Tree-sitter adapters for 8 languages.

## Non-negotiable security
Never execute, evaluate, require, import, build, or test uploaded code.
Do not git-clone remote URLs or fetch network resources from projects.
Treat ZIP paths, symbolic links, SARIF URIs and AST text as untrusted.
Never interpolate user input into shell commands.
Use file IDs + authorization for source reads.
Do not leak source text, secrets or paths into logs.

## Architecture
Controllers are thin. Keep parsing in analyzer/ and business rules
in app/services. Analyzer emits protocol-v1 JSONL only.
Persist snapshots immutably. Exact graph links only;
record unresolved references separately.
Never label unscanned code as secure.

## Workflow
Start with Stage 0 compatibility tests. Then implement Stages 1-6.
Prefer a minimal end-to-end vertical slice before broad features.
For each stage: tests first, small changes, run all relevant checks,
report files changed, commands run, results and remaining risks.
Do not silently replace requirements with guesses.
Record decisions in docs/adr/ if external APIs differ.
Do not proceed past a failing stage gate.

## Required test gates
Rails models/requests/jobs, pytest golden fixtures per language,
security regressions, JS tests, Playwright E2E.
All 20 acceptance tests must pass for v1.0.

## Definition of done
The app can import a safe ZIP or registered local repo, parse all
8 languages, render a searchable 3D universe, inspect source lines,
import SARIF, compare local Git snapshots, and run in Docker Compose.
