---
name: rails-auditor
description: >-
  Audits uncommitted Rails 8+ changes against rails-expert guidelines, best
  practices, security, performance, and breaking-change risks. Use when asked
  to review, audit, or sanity-check Rails code changes before committing.
---

# Rails Auditor

Audit uncommitted changes in the workspace. **Read-only by default**: report
findings and propose fixes without modifying files unless explicitly asked.

## 1. Load Standards & Gather Context

1. Read [rails-expert](../rails-expert/SKILL.md) for project `Constraints`
   (`MUST DO` / `MUST NOT DO`) and the `Commit Message Convention` (and load
   files from `../rails-expert/references/` as needed).
2. Inspect all uncommitted work (staged, unstaged, and untracked files):
   - `git status`
   - `git diff` and `git diff --cached`
   - Read any new untracked files and the **full** surrounding context of
     modified files (models, controllers, routes, views, jobs, migrations,
     tests), not just diff hunks, to catch callers or templates broken outside
     the diff.

## 2. Audit Checklist

Verify compliance with `rails-expert` constraints, plus these audit-specific
checks:

- **Functionality & Breaking Changes**
  - Broken routes, missing controller actions, or mismatched `before_action` filters
  - Page-level tabs implemented as Turbo Frames or cookies instead of canonical routes with Turbo Drive links (ADR 0019 / ADR 0022)
  - `turbo_frame_tag` / `dom_id` / Turbo Stream target mismatches between views and controllers
  - `htmx` mismatches: missing `HX-Request` partial branches, mismatched `hx-target` IDs, or full-layout responses returned for fragment swaps
  - Broken or missing Gretel breadcrumb definitions in `config/breadcrumbs.rb`
  - Hotwire/view issues: missing `data: { turbo_method: ... }` on `link_to` / `button_to`, or missing fallback formats on Turbo Stream responses
  - Job argument serialization issues (passing Active Record objects instead of IDs) or non-idempotent retries
  - Unhandled edge cases, nil dereferences, or missing `status: :unprocessable_entity` on failed renders
- **Migrations & Workspace Drift**
  - Non-reversible migrations or missing `null: false` / defaults
  - Accidental drift in `db/schema.rb` or `Gemfile.lock`, or leftover debug artifacts (`binding.pry`, `debugger`, `puts`, `console.log`, `.DS_Store`)
- **Security**
  - Missing Pundit `authorize` call, or bare `authorize` on actions whose policy method does not match (e.g., use `authorize @course, :show?`)
  - Unscoped lookups (e.g., `Project.find(params[:id])` instead of scoping through parent association like `@course.projects.find(params[:id])`)
  - Missing `rate_limit` on new authentication, password, invitation, or email-triggering endpoints
  - State-mutating `GET` routes (especially links sent in emails)
  - Raw non-expiring database tokens used for new verification, invite, or reset flows instead of Rails 8 `generates_token_for`
  - Password change/reset flows missing minimum length checks, current-password verification, or `user.sessions` revocation
  - Missing `strong_parameters` or overly permissive `.permit(...)`
- **Style & Maintainability**
  - Adherence to ProPro's linters (`rubocop`, `@herb-tools/linter`, `eslint`, `prettier` via `bin/auto_format_lint`), Tailwind CSS v4 semantic tokens (`app/assets/tailwind/application.css`), and `.rubocop.yml` rules (do not require `# frozen_string_literal: true`)

## 3. Verification

- Do **not** run `bin/ci`, `bin/rails test`, `bin/auto_format_lint`, or `bundle exec rubocop` by default (they are already run during `rails-expert` implementation), unless the user explicitly asks.
- If migrations were added/changed, run `bin/rails db:migrate:status`.

## 4. Output Format

Present findings grouped by severity. For each finding, cite exact `file:line`
references, explain *why* it matters, and include a minimal code snippet for the fix:

1. **Blockers / Breaking Bugs** (must fix before commit)
2. **Security & Data Integrity**
3. **Performance & N+1 Risks**
4. **Test Gaps** (missing edge cases or untested paths; include `db:migrate:status` output if migrations changed)
5. **Style & Maintainability** (nits / Rails conventions)
6. **Verdict & Commit Message**: State whether the diff is ready to commit; if ready (or once fixed), propose a commit message following `rails-expert`'s Commit Message Convention.
7. **Follow-Up LLM Prompt**: Always present recommended actions as a self-contained, copyable prompt (in a fenced code block) that can be pasted directly into the original development thread (including exact `file:line` references, fixes/tests to add, and verification commands to re-run; if no actions are recommended, state that none are needed).
