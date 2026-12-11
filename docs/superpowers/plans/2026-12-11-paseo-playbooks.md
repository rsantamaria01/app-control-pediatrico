# Paseo Playbooks Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add validated feature, bugfix, chore and release playbooks with gated merging, local checks and managed preview.

**Architecture:** Shared roles and a hidden change sub-playbook drive build/check/review loops. Feature, bugfix and chore add their specialized lead-in before a shared PR/CI/preview/merge sequence; release uses a separate version/changelog/main flow. Scripts own deterministic GitHub and managed-service operations.

**Tech Stack:** Paseo playbooks YAML, Bash, gh, pnpm/Vitest.

**Spec:** Raul's accepted 2026-12-11 job prompt (this run).

## Global Constraints

- Only this worktree, no direct main checkout changes; no merge without Raul's gate.
- Source branch feat/alpha; release branch release/v… targeting main; no changes to ci.yml.
- Host CT 157 allows one web preview and at most two Vitest threads; do not run Docker jobs locally.
- Push milestones and open a draft PR into feat/alpha; merge remains Raul's decision.

## Review Focus

- A failed lint command must exit nonzero with a final JSON summary (Task 3 test).
- A GitHub workflow waiting with no run yet must remain pending, not pass (Task 3 test).
- A non-green CI job must prevent merging even if the top-level workflow finished (Task 3 test).
- An existing preview occupying port 3400 must not be replaced or stopped (Task 3 test).
- A PR whose head changes after approval must not merge (Task 3 use `--match-head-commit`).

---

### Task 1: Preview foundation and repository guidance

**Files:** cherry-pick changes to `paseo.json`, `nuxt.config.ts`, `server/auth.config.ts`, associated tests; modify `AGENTS.md`.

- [ ] Cherry-pick `8ae6903 4c03e9d` with `-x`; run their focused unit tests.
- [ ] Update Current mode and Playbooks section for playbook push/open PR versus manual job rules.
- [ ] Commit and push milestone; confirm main checkout HEAD unchanged.

### Task 2: Playbook graphs

**Files:** create `.paseo/plugins/playbooks/defaults/main.yaml`, `roles/{planner,builder,reviewer}/{role.yaml,instructions.md}`, `{change,feature,bugfix,chore,release}.yaml`.

- [ ] Write roles and graphs: conditional plan gate, failing regression first, shared change review loop, deterministic post-review steps, release gate.
- [ ] Run `validate_playbooks`, fix all errors, then commit and push milestone.

### Task 3: Workflow scripts

**Files:** create `.paseo/plugins/playbooks/scripts/{checks,open-pr,wait-ci,preview,merge-pr}.sh`, script tests in `test/` if practical.

- [ ] Write failing behavior tests with isolated git/fake external commands.
- [ ] Implement scripts, executable bits, and JSON script outputs; re-run tests and validation.
- [ ] Prove real checks pass and deliberately broken lint returns nonzero with JSON summary; restore source.
- [ ] Commit and push milestone.

### Task 4: Final verification and review handoff

- [ ] Run lint, typecheck, unit and affected integration tests with host env; inspect other heavy processes before heavy runs.
- [ ] Start managed web service through Paseo, check health and tunnel URL, stop it.
- [ ] Open draft PR, wait for all CI jobs green; report PR URL and preview URL; tidy artifacts without removing unrelated worktrees.
