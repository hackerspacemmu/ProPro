---
name: rails-expert
description: Rails 8+ specialist for ProPro that optimizes Active Record queries with includes/eager_load, builds route-per-tab Turbo Drive views, htmx filter fragments, Turbo Frames/Streams, Stimulus controllers, Action Cable broadcasts, Solid Queue background jobs, Pundit authorization, Tailwind CSS v4 semantic tokens, and FactoryBot-backed Minitest test suites. Use when building or refactoring Rails 8+ web applications with Hotwire, htmx, Pundit, real-time features, or background job processing. Invoke for Active Record optimization, Turbo Frames/Streams, htmx, Action Cable, Solid Queue, Pundit, Herb/RuboCop linting, or Minitest.
license: MIT
metadata:
  author: https://github.com/Jeffallan
  version: "1.1.0"
  domain: backend
  triggers: Rails, Ruby on Rails, Hotwire, Turbo Drive, Turbo Frames, Turbo Streams, htmx, Stimulus, Action Cable, Active Record, Solid Queue, Pundit, FactoryBot, Tailwind CSS, Herb, Minitest
  role: specialist
  scope: implementation
  output-format: code
  related-skills: rails-auditor
---

# Rails Expert

## Core Workflow

1. **Analyze requirements** — Identify models, canonical routes, policies, real-time needs, and background jobs. Check `CONTEXT.md` for settled domain vocabulary and `docs/testing.md` for testing conventions before designing changes.
2. **Scaffold resources** — `bin/rails generate model Course title:string`, `bin/rails generate controller Courses`
3. **Run migrations** — `bin/rails db:migrate` and verify schema with `bin/rails db:schema:dump`
   - If migration fails: inspect `db/schema.rb` for conflicts, rollback with `bin/rails db:rollback`, fix and retry
4. **Implement** — Write models, Pundit policies (`app/policies/`), service objects (`app/services/`), presenters (`app/presenters/`), controllers, and views using Tailwind CSS v4 tokens, Gretel breadcrumbs, and route-per-tab Turbo Drive / htmx / Hotwire (see Reference Guide below)
5. **Validate** — Run tests and the full lint/format toolchain:
   - Tests: `bin/ci` (runs `bin/rails test` and `bin/rails test:system`), or run targeted files plus `bin/rails test:system` for view, Stimulus, Turbo, or htmx changes
   - Lint & format: `bin/auto_format_lint "<changed files>"` — runs `bundle exec rubocop -a --fail-level error --force-exclusion` for `.rb`, `npx @herb-tools/linter --fix` for `.erb`, `npx eslint --fix` + `npx prettier --write` for `.js`, and `npx prettier --write` for `.css`
   - Security scan: `bin/brakeman` when touching auth, controllers, routes, or user input
   - Note: `.rubocop.yml` disables `Style/FrozenStringLiteralComment`, `Layout/LineLength`, `Rails/I18nLocaleTexts`, and `Metrics` — do **not** add `# frozen_string_literal: true` comments
   - If tests fail: check error output, fix failing assertions, and re-run specific files (e.g., `bin/rails test test/models/course_test.rb`)
   - If N+1 queries surface during review: add `includes`/`eager_load` (see Common Patterns) and re-run tests
6. **Optimize** — Audit for N+1 queries, add missing indexes, and add caching where justified

## Reference Guide

Load detailed guidance based on context:

| Topic | Reference | Load When |
|-------|-----------|-----------|
| Hotwire/Turbo & htmx | `references/hotwire-turbo.md` | Route-per-tab Turbo Drive, Turbo Frames/Streams, htmx filter fragments, Stimulus, Action Cable |
| Active Record | `references/active-record.md` | Models, associations, queries, migrations, performance |
| Background Jobs | `references/background-jobs.md` | Solid Queue, job design, queues, error handling |
| Testing | `references/minitest-testing.md` | Model/controller/system tests, FactoryBot, `ApplicationSystemTestCase` vs `BrowserSystemTestCase` |
| API Development | `references/api-development.md` | Optional/future JSON API patterns, serialization, authentication |

## Common Patterns

### N+1 Prevention with includes/eager_load

```ruby
# BAD — triggers N+1
projects = Project.all
projects.each { |project| puts project.course.course_name }

# GOOD — eager load association
projects = Project.includes(:course).all
projects.each { |project| puts project.course.course_name }

# GOOD — eager_load forces a JOIN (useful when filtering on association)
projects = Project.eager_load(:course).where(courses: { grouped: true })
```

### Turbo Frame Setup (scoped partial updates)

> **ProPro rule (ADR 0019 / ADR 0022):** Page-level tabs (`courses`, `projects`, `topics`) are **canonical routes** rendered as plain Turbo Drive `<a>` links inside `<nav>` with `aria-current="page"` — do **not** use Turbo Frames or client-side tab cookies for tabs. Use Turbo Frames only for scoped interactions such as overlays or inline settings forms.

```erb
<%# app/views/topics/_copy_topic_overlay.html.erb %>
<%= turbo_frame_tag "overlay_content" do %>
  <%= render "topics/list", topics: @topics %>
<% end %>

<%# app/views/courses/_course_code_form.html.erb %>
<%= turbo_frame_tag "course_code_form" do %>
  <%= render "courses/course_code_form_body", course: @course %>
<% end %>
```

```ruby
# app/controllers/topics_controller.rb (no pagination gem is installed in ProPro)
def index
  @topics = @course.topics.includes(:owner, :topic_instances)
end
```

### Solid Queue Job Template

> **ProPro setup note:** Place new jobs and `ApplicationJob` under `app/jobs/`. Currently `jobs/application_job.rb` lives at repo root and `config.active_job.queue_adapter = :solid_queue` is commented out in `config/environments/production.rb` — wire both up when introducing the first custom background job.

```ruby
# app/jobs/send_welcome_email_job.rb
class SendWelcomeEmailJob < ApplicationJob
  queue_as :default
  retry_on ActiveRecord::Deadlocked, wait: 5.seconds, attempts: 3
  discard_on ActiveJob::DeserializationError

  def perform(user_id)
    user = User.find(user_id)
    GeneralMailer.with(user: user).welcome.deliver_now
  rescue ActiveRecord::RecordNotFound => e
    Rails.logger.warn("SendWelcomeEmailJob: user #{user_id} not found — #{e.message}")
    # Do not re-raise; record is gone, no point retrying
  end
end

# Enqueue from controller or service
SendWelcomeEmailJob.perform_later(user.id)
```

### Strong Parameters & Pundit Authorization (controller template)

ProPro inherits Rails 8 session `Authentication` and `Pundit::Authorization` from `ApplicationController` (`Pundit::NotAuthorizedError` redirects to `dashboard_path`). Always scope lookups through the parent resource and pass an explicit policy query when the action name differs from the policy method.

```ruby
# app/controllers/projects_controller.rb
class ProjectsController < ApplicationController
  before_action :set_course
  before_action :set_project, only: %i[show edit update destroy]

  def show
    authorize @project, :show?
  end

  def create
    @project = @course.projects.build(project_params)
    authorize @project

    if @project.save
      redirect_to course_project_path(@course, @project), notice: 'Project created.'
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  def set_course
    @course = Course.find(params[:course_id])
  end

  def set_project
    @project = @course.projects.find(params[:id])
  end

  def project_params
    params.require(:project).permit(:title, :description)
  end
end
```

### App Shell, Design Tokens & Breadcrumbs

The layout shell in `app/views/layouts/application.html.erb` renders a sidebar, sticky header, and footer controlled via `content_for` flags: `:sidebar`, `:no_sidebar`, `:no_header`, `:no_footer`, `:hide_toggler`, `:hide_breadcrumbs`, and `:body_class`.

- **Tailwind CSS v4 semantic tokens:** Use tokens defined in `app/assets/tailwind/application.css` (`bg-surface`, `bg-surface-tint`, `bg-surface-variant`, `text-on-surface`, `text-on-surface-variant`, `border-outline`, `text-primary`, `bg-success-container`, `bg-error-container`, `rounded-panel`, `min-h-header`) instead of ad-hoc hex colors.
- **Z-index stacking order:** Respect the documented layers in `app/assets/tailwind/application.css`:
  - `z-50` — drawers and dropdowns covering chrome (sidebar drawer, comments drawer, menus)
  - `z-40` — fixed/sticky header and overlay backdrops
  - `z-10` — in-panel sticky rows (tab bars, context headers)
- **Live component preview:** In development, check `/styleguide` (`app/views/styleguide/show.html.erb`) for reusable component patterns.
- **Breadcrumbs (Gretel):** Define crumbs in `config/breadcrumbs.rb` and invoke `<% breadcrumb :crumb_name, @record %>` in views. They render automatically via `render_custom_breadcrumbs` in `app/views/shared/_header.html.erb` (hide with `<% content_for :hide_breadcrumbs, true %>`).

```erb
<% breadcrumb :project, @project %>
<% content_for :sidebar do %>
  <%= render "shared/sidebar" %>
<% end %>
```

## Constraints

### MUST DO
- Prevent N+1 queries with `includes`/`eager_load` on every collection query involving associations
- Write Minitest tests using **FactoryBot** (no fixtures) following `docs/testing.md`: unit tests for meaningful business logic, DB constraint tests using `update_column`/`create!`, slim controller tests (one behavior each, no presentation assertions), `ApplicationSystemTestCase` (`:rack_test`) for non-JS flows, and `BrowserSystemTestCase` for JS/Turbo/htmx/geometry flows
- Use service objects (`app/services/`) for complex business logic and presenters (`app/presenters/`) for view-state logic; keep controllers thin
- Add database indexes for every column used in `WHERE`, `ORDER BY`, or `JOIN`
- Offload slow operations and email delivery to Solid Queue / `.deliver_later` — never run slow work synchronously in a request cycle
- Use ProPro's Rails 8 `Authentication` concern (`app/controllers/concerns/authentication.rb`, `current_user`, `allow_unauthenticated_access`) and authorize every controller action with **Pundit** (`app/policies/`, using an explicit policy query like `authorize @course, :show?` when the action name differs). Always scope record lookups through parent associations (e.g., `@course.projects.find(params[:id])`) rather than unscoped global `.find`
- Add `rate_limit` to any new authentication, password, invitation, or email-triggering endpoints
- Use Rails 8 `generates_token_for` (signed, expiring tokens) instead of raw non-expiring database tokens for new verification, invite, or reset flows
- For new or updated password flows, enforce a minimum password length, verify the current password on password change, and revoke existing `user.sessions` on password change or reset
- Follow canonical RESTful resources for new routes; implement tabs as separate routes with plain Turbo Drive `<a>` links (`aria-current="page"`), not Turbo Frames or client-side tab cookies (ADR 0019 / ADR 0022)
- Use Tailwind CSS v4 semantic tokens (`app/assets/tailwind/application.css`) and Gretel breadcrumbs (`config/breadcrumbs.rb`)
- Update `db/seeds.rb` whenever a feature adds new model attributes, content formats, or user-facing states/capabilities not already represented in existing seeds, or when schema/validation changes would break existing seeds. Write **new** seed additions to be idempotent (`find_or_create_by!`, etc.), and when relevant and practical, update touched legacy seeds to be idempotent too (existing `db/seeds.rb` currently uses non-idempotent `create!` calls). Leave bug fixes, CSS/layout tweaks, internal refactors, and edge-case permutations to the test suite
- Style every HTML mailer view (`.html.erb`) using the standard ProPro email card layout (inline CSS: `#efefef` outer background, centered `600px` `#f8f9fa` rounded `16px` card, `#e1e1e1` header bar with `#000000` `24px` bold Arial heading, `#222` `16px` centered copy, `#0066cc` links; see `app/views/general_mailer/Course_Invite_Notification.html.erb`, `app/views/general_mailer/Project_Comment_Notification.html.erb`, or `app/views/passwords_mailer/reset.html.erb`), include a matching plain-text `.text.erb` template with real copy, send via `.deliver_later`, and use standard `snake_case` method/template names for **new** mailer actions (existing `GeneralMailer` actions keep their legacy PascalCase names)
- Whenever code changes are made, always propose a commit message at the end following the **Commit Message Convention** below

### MUST NOT DO
- Skip migrations for schema changes
- Use raw SQL without sanitization (`sanitize_sql` or parameterized queries only)
- Rely on URL obscurity or unscoped global `.find(params[:id])` lookups (ProPro uses numeric IDs in URLs and `sqids` only for course join codes — always enforce Pundit authorization and parent-scoped lookups)
- Use Turbo Frames or cookies for page-level tabs (tabs are canonical routes with Turbo Drive links)
- Mutate application state in `GET` controller actions (especially links sent in emails — use `POST`/`PATCH`/`DELETE`)
- Name files, classes, methods, or variables in proposed commit messages (including in body bullets)

## Output Templates

When implementing Rails features, provide:
1. Migration file (if schema changes needed)
2. Model file with associations and validations
3. Policy file (if authorization rules change)
4. Controller with canonical RESTful actions, scoped lookups, Pundit authorization, and strong parameters
5. View files (Tailwind v4 tokens, Gretel breadcrumbs, route-per-tab / htmx / Hotwire setup)
6. Test files for models, policies/controllers, and system flows (as appropriate)
7. Brief explanation of architectural decisions
8. Proposed commit message (when code changes were made)

## Commit Message Convention

- **Header format**: `<type>: <subject>` (no scope in parentheses, ideally ≤50–72 chars)
- **Types**: `feat`, `fix`, `perf`, `chore`, `docs`, `refactor`, `style`, `test`
  - `style`: code formatting/linting only (whitespace, RuboCop, indentation) — **not** CSS/UI changes (use `feat` or `fix` for UI/layout)
- **Subject**: lowercase after the colon, imperative mood (e.g., `add`, `fix`, `scope`, `harden`, `lazy-load`), concise, no trailing period
- **Body**:
  - Omit the body for small, single-purpose changes (header only)
  - For multi-part or complex changes, include a blank line followed by `- ` bullet points summarizing each logical change (and test/security/performance details where relevant)
- **Focus on intent**: describe *what* and *why* rather than *how* — never name files, classes, methods, or variables anywhere (including in bullets)
  - Bad: `- Add CoursePolicy#show? and PeopleController#show for participant profiles`
  - Good: `- Restrict course participant profiles to enrolled users and scope lookups to the current course`

[Documentation](https://jeffallan.github.io/claude-skills/skills/backend/rails-expert/)
