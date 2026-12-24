# Minitest Testing

ProPro uses **Minitest** with **FactoryBot** and **Faker** — there is **no `test/fixtures/` directory** and **no Devise**. See `docs/testing.md` for the project's testing philosophy.

## Test Setup

```ruby
# test/test_helper.rb
ENV['RAILS_ENV'] ||= 'test'
require_relative '../config/environment'
require 'rails/test_help'

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)
    fixtures :all

    include FactoryBot::Syntax::Methods
  end
end
```

ProPro defines **two** system-test base classes in `test/application_system_test_case.rb`, both including `FactoryBot::Syntax::Methods`, `TestSupport::WithClues` (automatic browser log + HTML dump on failure), and `self.fixture_table_names = []`:

- **`ApplicationSystemTestCase`** (`driven_by :rack_test`) — default for non-JavaScript user flows.
- **`BrowserSystemTestCase`** (`driven_by :propro_headless_chrome`) — for flows that need JavaScript, Turbo Drive/Streams, htmx, or viewport geometry. Runs with `use_transactional_tests = false`, `DatabaseCleaner.strategy = :truncation`, `viewport_size = [1280, 900]`, and `Capybara.default_max_wait_time = 5`. Provides `wait_for_turbo`.

Both provide `login_as(user, password: 'password')`, which visits `login_path` and submits the session login form (with bounded retries for parallel load).

## FactoryBot & Faker (No Fixtures)

Create test data using factories in `test/factories/*.rb` (`courses.rb`, `enrolments.rb`, `users.rb`, `projects.rb`, `project_instances.rb`, `project_groups.rb`, `project_group_members.rb`, `project_templates.rb`, `topics.rb`, `topic_instances.rb`):

```ruby
course = create(:course)
coordinator = create(:enrolment, :coordinator, course: course).user
student = create(:user)
create(:enrolment, user: student, course: course)
invited = create(:user, has_registered: false)
```

Keep factories minimal and valid so any test can call `create(:model)` without manual boilerplate.

## Model & Database Constraint Tests

Focus unit tests on models/methods that capture meaningful business logic and validations (`docs/testing.md`):

```ruby
# test/models/course_test.rb
require 'test_helper'

class CourseTest < ActiveSupport::TestCase
  def setup
    @course = Course.create!(
      course_name: 'Test Course',
      grouped: false
    )
  end

  test 'generate_coursecode! generates a code and saves it' do
    assert_nil @course.coursecode
    @course.generate_coursecode!
    assert_not_nil @course.reload.coursecode
    assert_operator @course.coursecode.length, :>=, 6
  end

  test 'generate_coursecode! raises error if course is grouped' do
    @course.update!(grouped: true)

    error = assert_raises(StandardError) do
      @course.generate_coursecode!
    end

    assert_equal "Course join code can't be used for grouped course", error.message
  end
end
```

Test database-level constraints directly by bypassing validations with `update_column` (or triggering PostgreSQL errors with `create!`):

```ruby
test 'enforces not-null constraint on course_name' do
  course = create(:course)
  assert_raises(ActiveRecord::NotNullViolation) do
    course.update_column(:course_name, nil)
  end
end
```

## Controller Tests (Integration Tests)

Keep controller tests slim: one behavior per test, focused on scoping, authorization, redirects, and state changes — avoid presentation assertions (`docs/tab-routes.md`):

```ruby
# test/controllers/people_controller_test.rb
require 'test_helper'

class PeopleControllerTest < ActionDispatch::IntegrationTest
  setup do
    @course = create(:course)
    @coordinator = create(:user)
    create(:enrolment, :coordinator, user: @coordinator, course: @course)

    @student = create(:user)
    create(:enrolment, user: @student, course: @course)
  end

  test 'renders for a coordinator' do
    sign_in @coordinator
    get course_person_path(@course, @student)
    assert_response :success
  end

  test 'a non-enrolled user is redirected to dashboard' do
    outsider = create(:user)
    sign_in outsider
    get course_person_path(@course, @student)
    assert_redirected_to dashboard_path
  end

  test 'a student from another course 404s' do
    outsider = create(:user)
    create(:enrolment, user: outsider, course: create(:course))

    sign_in @coordinator
    get course_person_path(@course, outsider)
    assert_response :not_found
  end

  test 'an invited (unregistered) student resolves' do
    invited = create(:user, has_registered: false)
    create(:enrolment, user: invited, course: @course)

    sign_in @coordinator
    get course_person_path(@course, invited)
    assert_response :success
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: 'password' }
  end
end
```

## Job Tests

```ruby
# test/jobs/notify_course_participants_job_test.rb
require 'test_helper'

class NotifyCourseParticipantsJobTest < ActiveJob::TestCase
  test 'enqueues job with course id' do
    course = create(:course)

    assert_enqueued_with(job: NotifyCourseParticipantsJob, args: [course.id]) do
      NotifyCourseParticipantsJob.perform_later(course.id)
    end
  end

  test 'handles missing record gracefully' do
    assert_nothing_raised do
      NotifyCourseParticipantsJob.perform_now(-1)
    end
  end
end
```

## Mailer Tests

```ruby
# test/mailers/general_mailer_test.rb
require 'test_helper'

class GeneralMailerTest < ActionMailer::TestCase
  test 'course invite notification' do
    course = create(:course)
    mail = GeneralMailer.with(course: course, email_address: 'student@example.com').Course_Invite_Notification

    assert_equal ['student@example.com'], mail.to
    assert_match course.course_name, mail.body.encoded
  end

  test 'password reset email' do
    user = create(:user)
    mail = PasswordsMailer.reset(user)

    assert_equal [user.email_address], mail.to
    assert_match 'reset', mail.body.encoded
  end
end
```

## System Tests

`bin/rails test` excludes `test/system/`; run system tests with `bin/rails test:system` (or run both via `bin/ci`).

### Non-JS flow (`ApplicationSystemTestCase`, `:rack_test`)

```ruby
# test/system/courses/course_creation_test.rb
require 'application_system_test_case'

class CourseCreationTest < ApplicationSystemTestCase
  test 'creating a course' do
    user = create(:user)
    login_as user
    visit new_course_path

    fill_in 'Course name', with: 'Software Engineering'
    click_button 'Create Course'

    assert_text 'Software Engineering'
  end
end
```

### JS / Turbo / geometry flow (`BrowserSystemTestCase`, `:propro_headless_chrome`)

```ruby
# test/system/courses/course_tab_navigation_test.rb
require 'application_system_test_case'

class CourseTabNavigationTest < BrowserSystemTestCase
  setup do
    @course = create(:course)
    @coordinator = create(:enrolment, :coordinator, course: @course).user
  end

  def current_tab
    page.evaluate_script(
      "document.querySelector('[data-testid=\"content-tabs\"] a[aria-current=\"page\"]')?.textContent.trim()"
    )
  end

  test 'clicking a tab link navigates to its route and browser back restores Overview' do
    login_as @coordinator
    visit course_path(@course)
    wait_for_turbo
    assert_equal 'Overview', current_tab

    click_link 'Topics'
    wait_for_turbo
    assert_current_path course_topics_path(@course)
    assert_equal 'Topics', current_tab

    page.go_back
    wait_for_turbo
    assert_current_path course_path(@course)
    assert_equal 'Overview', current_tab
  end
end
```

### ProPro System Test Conventions

- **Choose the lightest driver:** Use `ApplicationSystemTestCase` (`:rack_test`) for non-JS user flows; use `BrowserSystemTestCase` (`:propro_headless_chrome`) only when JavaScript, Turbo Drive/Streams, htmx, or viewport geometry is required.
- **Authenticate with `login_as(user)`:** Inherited from `ApplicationSystemTestCase` (do not use Devise helpers).
- **`data-testid` policy (`docs/testing.md`):** Add `data-testid` only to elements belonging to core user flows — adopt it the first time a test has to be updated due to a DOM change instead of coupling assertions to brittle CSS/DOM structure.
- **Wait for Turbo:** Call `wait_for_turbo` around Turbo navigations in `BrowserSystemTestCase` before interacting with controls.
- **Headless Chrome focus & dropped first-click caveats (ADR 0019):** `document.hasFocus()` is `false` in headless Chrome, so assert focus through `document.activeElement` (never the `:focus` pseudo-class). Default to normal `click_link` / `click_button`; only fall back to scripted `execute_script('this.click()')` (which bypasses hit-testing) or a `KeyboardEvent` on `window` when headless Chrome demonstrably drops an initial click or OS-level key press under parallel load.
- **Failure clues:** `TestSupport::WithClues` automatically dumps browser console logs and page HTML whenever a system test fails.

## Testing Turbo & htmx Responses

```ruby
test 'responds with turbo stream' do
  sign_in @coordinator
  post update_coursecode_course_path(@course), as: :turbo_stream

  assert_response :success
  assert_match 'turbo-stream', response.body
end

test 'responds with partial fragment for htmx request' do
  sign_in @coordinator
  get course_people_path(@course), headers: { 'HX-Request' => 'true' }

  assert_response :success
  assert_no_match '<html', response.body
end
```

## Common Assertions

```ruby
# Response assertions
assert_response :success           # 200
assert_response :redirect          # 3xx
assert_response :not_found         # 404
assert_redirected_to dashboard_path

# Content assertions
assert_match 'expected text', response.body
assert_select 'h1', 'Page Title'

# Database change assertions
assert_difference('Course.count') { post courses_path, params: { course: { course_name: 'New' } } }
assert_no_difference('Course.count') { delete course_path(@course) }

# Flash assertions
assert_equal 'Success!', flash[:notice]
assert_equal 'Error!', flash[:alert]

# Object assertions
assert course.valid?
assert_not course.valid?
assert_includes course.errors[:course_name], "can't be blank"
```

## Time-Dependent Tests

```ruby
test 'token expires after ttl' do
  travel_to Time.zone.parse('2026-01-15 10:00:00') do
    user = create(:user)
    token = user.password_reset_token

    travel 16.minutes

    assert_raises(ActiveSupport::MessageVerifier::InvalidSignature) do
      User.find_by_password_reset_token!(token)
    end
  end
end
```

## Best Practices

- Use **FactoryBot** (`create(...)` / `build(...)`) and Faker — never add fixtures
- Follow `docs/testing.md`: test business logic, validations, DB constraints (`update_column`/`create!`), and core user flows
- Keep controller tests slim: one behavior per test, focused on auth/scoping/state rather than presentation markup
- Use `ApplicationSystemTestCase` (`:rack_test`) by default; reserve `BrowserSystemTestCase` for JS, Turbo, htmx, or geometry tests
- Use `login_as(user)` in system tests and `post session_path, ...` in integration tests
- Use `assert_difference` / `assert_no_difference` for state changes and `travel_to` for time-dependent tests
- Validate with `bin/ci` (runs both `bin/rails test` and `bin/rails test:system`)
