# AGENTS.md — app-control-pediatrico

Clinical web app (installable PWA) for doctors to record pediatric measurements and plot verified
WHO growth standards. Guardians see only their own children's approved shareable information.

## Current mode (change only this block when Raul changes the mode)
- **Parity in progress** (Raul 2026-11-18): design parity is NOT approved yet. CI is back on.
- Up to two jobs run in parallel on CT 157, each in its own Paseo workspace (worktree + branch).
  Stay inside your job's scope; the other job owns its files.
- Agent jobs: commit locally as often as you like. **Never `git push` until Raul says OK in the chat**
  after he reviews your work. Playbook runs may push and open PRs through `open-pr.sh`;
  they merge by themselves once GitHub CI passes (Raul 2026-12-16); UI changes first pass his
  `ui_gate`. CI runs on every push.
- `docs/design/DESIGN.md` is the spec. The design-fidelity skill stays suspended: no artboard
  comparisons; Raul reviews by eye in the workspace's Paseo Server Browser.
- Pending parity items: DESIGN.md «Pendiente de aprobación».

## Stack
- Nuxt 4 (compatibility version 5), TypeScript, Vue pages + Nitro server routes, one app.
- Nuxt UI v4 (Tailwind CSS v4). UI text in Spanish; code, identifiers and commits in English.
- PostgreSQL 18 via Drizzle ORM (`server/db/schema.ts`, migrations in `server/db/migrations`).
- Valkey (Redis protocol) for cache, sessions and rate limits. RustFS (S3, path-style) for files.
- Auth: Better Auth through its Nuxt module: username + password, DB sessions, invitation-only accounts and roles. Email is for invitation and password recovery, never OTP sign-in (P6 superseded 12 Nov 2026).
- Charts: ECharts via `vue-echarts`, client-only components.
- PWA: `@vite-pwa/nuxt`. Validation: Zod, shared by forms and server routes.
- Tests: Vitest (`test/unit`, `test/integration`), Playwright (`test/e2e`).

## Where you run
- Agents started from Paseo run on the host of CT 157 (`rs-lxc-35`, 12 GB RAM), inside a Paseo
  workspace: a git worktree of `/root/projects/app-control-pediatrico` on its own branch.
  Run `pnpm install` once in the workspace before anything else.
- Dev services are published on loopback for host-side agents. Load them before tests or scripts:
  `set -a; . /root/.config/app-monitoreo-pediatrico/host-dev.env; set +a`
  (Postgres `127.0.0.1:5433`, Valkey `127.0.0.1:6380`, RustFS `127.0.0.1:9010`). Test data only.
- Never bind dev services to `0.0.0.0`.

## Workflow (one job = one Paseo workspace = one branch)
1. Work only in your Paseo workspace; branches start from `feat/alpha` and use
   Conventional Branch prefixes: `feature/`, `bugfix/`, `chore/`, `release/`.
2. UI jobs only: the dev server for review is the `web` service in `paseo.json`
   (`nuxt dev` with hot reload; it loads `host-dev.env` and
   `/root/.config/app-monitoreo-pediatrico/ui-dev.env`). Start it from Paseo, not by hand. It serves
   the demo DB with role emulation on Paseo's assigned port/tunnel. Raul reviews in the workspace's
   Server Browser. You cannot drive that browser: verify with tests or `curl`. Keep the worktree
   buildable: a broken file shows Raul an error overlay. Non-UI jobs never start a dev server.
3. Agent jobs, before asking Raul to review: `pnpm lint && pnpm typecheck && pnpm test`, plus the integration
   tests for what you touched (`pnpm exec vitest run -c vitest.integration.config.ts <files>`).
   Playbook runs run only the tests for what they changed; GitHub CI runs the full suite.
4. Agent jobs: commit locally, tell Raul what to look at (path and role), and wait for his OK
   before pushing and opening the PR into `feat/alpha`. Playbook runs use `open-pr.sh` to
   push and open PRs without that intermediate OK. Merging an agent job's PR is Raul's decision;
   playbook runs merge on green CI.
5. Before pushing, update against the latest target branch and rerun the checks.

## Playbooks
- `.paseo/plugins/playbooks/` owns feature, bugfix, chore and release workflows (v2, 2026-12-16):
  evidence → [plan + gate | reproduce] → implement ⇄ review → `ui_gate` (`ui: yes`) → docs →
  record → PR → GitHub CI → merge. GitHub CI is the only full suite: no local checks step, and
  agents run only the tests for what they changed. A red CI loops back to implement with the
  failed-job log (`/root/scratch/ci-logs/<run>/`). Release PRs target `main`, then `main` is
  synced into `feat/alpha`; other PRs target `feat/alpha`.
- Implementer agents do not push or merge. A blocked agent reports `blocked`; Raul answers at
  the gate. Plan rejection loops to planning (five rounds); `ui_gate` rejection loops to
  implement (three rounds) with Raul's comment as feedback.
- `ui_gate` serves the run's current commit from its own workspace `web` service (`ui-preview.sh`, Paseo port and
  tunnel) before any PR; the run's workspace is archived when it ends. Never use the retired
  production preview stack.
- Every run updates the docs it made untrue (`docs`) and the OKF bundle in `knowledge/`
  (`record`) in the same PR.
- `open-pr.sh` requires a clean checkout except for the generated, untracked `.nuxtrc`;
  its PR body summarizes this run's commits, not a shared change list.
- CI is matched by commit SHA; `wait-ci.sh` requires the jobs ci, ops-smoke,
  docker-integration and alpha-production-checkpoint.
- Keep `defaults/main.yaml` (on-end archive/keep-failed, `on_request: authorize` (full agent autonomy, Raul 2026-12-16), gate delegation)
  and the Project Playbooks Manager definitions unchanged.

## Commands
- `pnpm test` — unit tests · `pnpm test:integration` · `pnpm test:e2e` — Playwright
- `pnpm lint` · `pnpm typecheck` · `pnpm build`
- `pnpm db:generate` / `pnpm db:migrate` — Drizzle migrations
- `pnpm dev` only through the `paseo.json` `web` service (Workflow step 2).

## Resource and safety rules (CT 157 ran out of RAM twice)
- Managed dev servers use separate Paseo-assigned ports; avoid unnecessary concurrent servers on the 12 GB host. No watch modes.
- One heavy run at a time on the host: before `pnpm build`, Playwright or a Compose checkpoint, check
  `pgrep -fa "nuxt build|playwright|vitest"`; wait if the other job is running one.
  Vitest at most 2 threads; Playwright at most 2 workers.
- Stop every server, browser and background process you start when its step ends (check with `ps`).
- Never put large files in `/tmp` on the CT host: it is tmpfs and lives in RAM. Use `/root/scratch/`.
- Never touch the `pediatria-preview` stack, `pediatria-live`/`pediatria-live-proxy` (retired), or
  the devcontainer's `/tmp/relay`.
- Databases: never drop, recreate or reset `pediatrico`, the demo DB
  `pediatrico_design_000000000000_test` (used by the UI dev server), or any database you did not
  create in the current job.
- Never run `git worktree prune`: other worktrees are registered with devcontainer paths.
- Never commit `.nuxtrc` (gitignored: `nuxt dev` generates it), `.env` or anything under `.worktrees/`.

## Specs and policies
- Spec: `docs/superpowers/specs/2026-11-12-first-release-design.md`; plan
  `docs/superpowers/plans/2026-11-12-clinical-alpha.md`; decisions `docs/decisions/`;
  pediatrician feedback `docs/clinical/2026-11-14-pediatrician-feedback-round-1.md`.
- `docs/design/DESIGN.md` is the authoritative design. When it and the board PNGs differ,
  DESIGN.md wins. Every decision from Raul goes into DESIGN.md (section + changelog,
  «Decidido por Raul <fecha>») in the same commit as the code. If DESIGN.md is silent, write your
  decision under «Pendiente de aprobación» and keep going.
- Catalog/draft policy: draft badge "Borrador - pendiente de revisión", facts only, provenance per
  entry, never copy third-party prose, never invent clinical or legal wording.
- PR gates: lint, typecheck, unit, integration (including Docker-only), Playwright, build. CI jobs:
  ci, ops-smoke, docker-integration, alpha-production-checkpoint (extend the checkpoint journey
  with each slice's main flow). Any PR into `main` needs full gates and green CI; release runs
  merge it automatically (Raul 2026-12-16).
- Run any new seed or migration once against a test DB before committing it.

## Domain rules (non-negotiable)
- Z-scores use the WHO LMS method with the disjoint-regression cap beyond ±3 SD
  (`shared/utils/zscore.ts`). Change it only with tests that pin the expected values.
- Indicators: length/height-for-age, weight-for-age, weight-for-length/height, BMI-for-age,
  head-circumference-for-age (WHO 2006, 0–5 years). WHO 2007 height/BMI-for-age (5–19 years)
  and weight-for-age (5–10 years) are later scope: show unavailable until validated; never use
  2006 rows outside their coverage.
- Sex is always filtered strictly (MALE/FEMALE); never mix reference curves.
- Base measurements are weight, measured length/height with position, head circumference and
  age; BMI, Z and percentiles are derived. Preserve immutable results with reference version/age basis.
- Reference data must come from official WHO tables with provenance and independent validation.
  Never generate, guess or mock LMS values in code that can reach a user. Board curves are fictional.
- Length (recumbent, < 24 months) and height (standing) require separate tables and verified
  0.7 cm adjustment. Corrected age applies through 24 months, or individually through 36 for
  extreme preterm patients; no Fenton in alpha, pending pediatrician review.
- Show raw Z (decimal comma and true minus), optionally WHO names, and provisional percentiles;
  no traffic-light labels. Strict unrounded comparisons at ±2/±3; no automatic trend flag.
  Provisional names, family wording, percentiles and thresholds need pediatrician demo review.
- The service worker must never cache authenticated HTML or clinical data: `/api/**` stays
  NetworkOnly; offline views show no cached records.
- Roles: ADMIN, DOCTOR, ASSISTANT, PATIENT. Doctors see all clinic patients; ADMIN alone has no
  clinical access. ASSISTANT manages scheduling and grants only with limited name/contact/status
  data, never charts. Guardians only see their own children's approved shareable information.
- One independent deployment and database per clinic; only logo and primary palette vary. Public
  base URL is deployment-configured, TLS is external, and app listens on port 3000.

## Secrets
- Never commit secrets. Dev keys come from the host file
  `/root/.config/app-monitoreo-pediatrico/secrets.env` through the devcontainer env.
- `.env` is for prod-like local runs only and is git-ignored.

## Memory (Hindsight MCP)
- Use only the bank `app-monitoreo-pediatrico` (the MCP URL is already scoped to it).
  Never read or write any other bank.
- Recall before starting a task; retain decisions, fixes and what was learned after it.

## Design reference
- The approved UI v1 lives in `docs/design/` (board sources, screenshots, prototype).
  Start at `docs/design/README.md`. Sample data and curves there are fictional.
- Build planning: `docs/handoff/planning.md`.

## Skills
Project skills live in `.agents/skills/`. Prefer them for: workflow and TDD (superpowers),
UI/UX design (ui-ux-pro-max), Nuxt UI components (nuxt-ui), browser testing (webapp-testing),
modern HTML/CSS/client JS (modern-web-guidance), this app's screens, charts, Z labels and copy
(control-pediatrico-ui). design-fidelity is suspended (see Current mode).

## Reporting
- Keep replies short. End each turn with what changed, what Raul should look at
  (`localhost:3400` path and role, for UI jobs), what is pending, and one line:
  `STATUS: OK`, `STATUS: NEEDS_REVIEW` or `STATUS: BLOCKED <reason>`.
