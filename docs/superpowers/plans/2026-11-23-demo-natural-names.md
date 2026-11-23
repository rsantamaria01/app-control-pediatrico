# Demo Natural Names Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the preview's fictional people look natural throughout the app, without changing clinical facts or resetting records.

**Architecture:** Keep current deterministic IDs and seed; rename only known demo rows and duplicated display fields in a guarded, repeatable transaction. Explicit old/new pairs permit an existing preview to migrate while refusing edits made outside the seed.

**Tech Stack:** TypeScript, Drizzle, PostgreSQL, Vitest.

**Spec:** `docs/superpowers/specs/2026-11-23-demo-natural-names-design.md` and Raul's request, 2026-11-23.

## Global Constraints
- Only `pediatrico_design_[12 hex]_test`; stable preview additionally requires `DEMO_SEED_DB` and `DEMO_SEED_CONFIRM=preview`.
- No reset, password change, clinical/WHO changes, or writes to rows not owned by demo seed.
- Keep `.invalid` email addresses and demo clinical disclaimers. No push before Raul's OK.

## Review Focus
- Changed patient/user names outside seed: refuse before mutation.
- Repeated seed: no further mutations or passwords printed.
- Appointments and requests: display names agree with patient and guardian names, even on existing preview.
- A guest-visible clinic remains explicitly demo; no changes to its settings beyond name.
- Existing booking/appointment with same deterministic ID but edited payload: reject instead of clobbering. `--reset` rejects edited seeded identities. Legacy preview placeholders are included only when their known IDs are present; relationships remain untouched.

---

### Task 1: Guard and rename seeded people and references

**Files:** Modify `scripts/demo-seed.ts`, `docs/demo/datos-demo.md`; test `test/integration/demo-seed-names.test.ts` (or focused assert-based disposable DB script if the harness already has a fitting integration convention).

**Interfaces:** Consume existing deterministic `id`, `children`, `staff`, and current `checkIdentity`; expose no new API.

- [ ] Write a failing focused integration check on a disposable `pediatrico_design_[12 hex]_test`: existing old names and linked appointment/request rows are upgraded while relationships remain unchanged, unrelated rows aren't touched, second run idempotent; edited seeded identities reject.
- [ ] Run RED with max 2 threads; confirm failure due to old labels.
- [ ] Replace seeded display names with natural invented family groups; add guarded transactional upgrade of old names in `patient`, `user`, `appointment.name/contact`, `booking_request.childName/guardianName`, and `clinicSettings.name`. Keep stable IDs, status and all medical text unchanged. Align `checkIdentity` and reset-clinic guard with both old/new names.
- [ ] Run focused test GREEN, verify relationship and visible-name consistency; commit locally with spec/plan/docs.

### Task 2: Apply safely to existing preview

**Files:** No other production file; operate only with approved stable preview env.

**Interfaces:** Run the same seed migration on preview without `--reset`.

- [ ] Before any write, inspect preview counts/names and assert DB identity; reject unexpected names or custom changes.
- [ ] Run guarded seed with `DEMO_SEED_CONFIRM=preview`, `DEMO_SEED_DB=pediatrico_design_000000000000_test`, no reset; avoid printing credentials.
- [ ] Verify all seeded names, appointments, booking requests and family associations in DB and reload UI with Shared Browser if session available.
- [ ] Run `pnpm lint && pnpm typecheck && pnpm test --maxWorkers=2`, report any integration/E2E not run, commit locally; never push without Raul's OK.
