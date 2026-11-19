# Family Switcher and Mobile Icons Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make child switching explicit in the family detail heading and reduce phone navigation text across all roles without changing route access.

**Architecture:** Replace only the family detail's sibling link row with a menu anchored to the child heading. Keep role-filtered destinations in the existing app shell; render icon-only controls below `sm`, with names exposed to assistive technology, preserving desktop text. Document Raul's decision in `DESIGN.md` in the same code commit.

**Tech Stack:** Nuxt 4, Vue, Nuxt UI v4, Tailwind CSS v4, Playwright tests.

**Spec:** `docs/design/DESIGN.md` §3, §5, §7; Raul's 2026-11-19 approved child-heading dropdown and phone icon navigation (Q4 B).

## Global Constraints

- No server API, schema, clinical wording, or permission changes. Child choices come solely from `/api/hijos`; the server still authorizes each destination.
- At phone widths (<640px), icon-only links retain accessible names, selected-state semantics and 44×44px targets; desktop (≥1024px) retains visible labels.
- Do not push before Raul's OK. Use only Shared Browser for manual browser review. Check other heavy commands before typecheck/Vitest/build.

## Review Focus

- One linked child: no unnecessary switcher; heading remains readable.
- Multiple linked children: menu only lists owned children, identifies current child, and navigates to the selected child's `/hijos/:id`.
- Long child name/320px reflow: button and actions wrap without horizontal page scroll.
- Guardian vs staff vs admin phone shell: icon-only bottom bar keeps exactly each role's existing destinations and `Más` menu.
- Keyboard/screen reader: child trigger, menu choices, section links and bottom bar have unambiguous accessible names and active state.

---

### Task 1: Family child switcher

**Files:** Modify `app/pages/hijos/[id]/index.vue`; test `test/e2e/guardian.spec.ts` (existing owned-child scenario); update `docs/design/DESIGN.md` §5 and changelog in same commit.

**Interfaces:** Consumes `child`, `children` from existing scoped fetches and `id` route param; produces heading menu navigation to `/hijos/${sibling.id}`.

- [ ] Write E2E assertions for a guardian with two linked children: button named `Cambiar hijo: <current name>`, menu choices only those two, current state, selecting the other changes URL/heading. Assert a one-child state has a plain heading. Run focused test to see the missing-button failure (if the disposable DB and browser are available; otherwise record why it could not run and do not claim red-green).
- [ ] Replace sibling nav with a `UDropdownMenu` trigger carrying the visible child name and chevron within the heading region. Do not offer a switcher if fewer than two owned children. Keep report/booking destinations and error behavior unchanged.
- [ ] Run focused test and inspect both widths in Shared Browser; verify keyboard choice and no scroll at 390px.

### Task 2: Phone icon navigation

**Files:** Modify `app/pages/hijos/[id]/index.vue`, `app/app.vue`; test `test/e2e/design-fidelity.spec.ts` (role navigation) and guardian E2E; update `docs/design/DESIGN.md` §3, §5 and changelog in same commit.

**Interfaces:** Consumes existing `mobileItems`, `mobileMoreItems`, `icons` and current route; produces same links/menu with icon-only presentation below `sm` and current/accessible labels unchanged.

- [ ] Add tests that at 390px each role's existing bottom links retain their href/accessible names, visible icon and current state while label text is visually hidden; assert `Más` remains named and opens existing admin links. For guardian section links, assert the three icon-only links have accessible names and correct destinations. Run focused tests red.
- [ ] Render icon-only bottom links at <640px with per-item name (`sr-only` text or `aria-label`), preserving visible names at `sm`/desktop, fixed nav destinations and 44px targets. Change only the three family section links to the same phone pattern. Keep existing Lucide icons and semantics.
- [ ] Run focused tests and inspect role navigation and child detail in Shared Browser at 390×844 and 1440×900 (measure actual viewport). Check icon-only focus, selected state, and no horizontal scroll.

### Task 3: Verification and local commit

**Files:** All files above; no additional production code.

- [ ] Check `pgrep -fa 'vue-tsc|vitest|nuxt typecheck|nuxt build'`; run `pnpm lint`, `pnpm typecheck`, `pnpm test --maxWorkers=2` sequentially; run touched E2E only if no other heavy process and environment permits.
- [ ] Commit DESIGN.md with code and tests locally; no push. Add review paths/roles to Paseo Progress; ask Raul to review in Shared Browser.
