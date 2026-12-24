# Background Jobs with Solid Queue

> **ProPro current setup note:** `solid_queue` is in `Gemfile`, `config/queue.yml`, `config/recurring.yml`, and `bin/jobs` exist, and mailers already use `.deliver_later`. However, `config.active_job.queue_adapter = :solid_queue` is still commented out in `config/environments/production.rb`, and `ApplicationJob` currently lives at `jobs/application_job.rb` (repo root). When introducing the first custom background job, place `ApplicationJob` and job classes under `app/jobs/` and enable `config.active_job.queue_adapter = :solid_queue`.

## Solid Queue Setup

```ruby
# Gemfile
gem "solid_queue"

# config/environments/development.rb
config.active_job.queue_adapter = :solid_queue

# config/environments/production.rb
config.active_job.queue_adapter = :solid_queue
config.solid_queue.connects_to = { database: { writing: :queue } }
```

```yaml
# config/queue.yml
default: &default
  dispatchers:
    - polling_interval: 1
      batch_size: 500
  workers:
    - queues: "*"
      threads: 3
      processes: <%= ENV.fetch("JOB_CONCURRENCY", 1) %>
      polling_interval: 0.1

development:
  <<: *default

test:
  <<: *default

production:
  <<: *default
```

Run the queue migrations:

```bash
bin/rails solid_queue:install:migrations
bin/rails db:migrate
```

## Basic Job Design

```ruby
# app/jobs/email_sender_job.rb
class EmailSenderJob < ApplicationJob
  queue_as :default

  def perform(user_id, email_type)
    user = User.find(user_id)
    UserMailer.send(email_type, user).deliver_now
  end
end

# Usage
EmailSenderJob.perform_later(user.id, :welcome)

# Perform at specific time
EmailSenderJob.set(wait: 1.hour).perform_later(user.id, :reminder)
EmailSenderJob.set(wait_until: Date.tomorrow.noon).perform_later(user.id, :digest)
```

## Queue Priority

Solid Queue dispatches jobs per-queue. Configure worker queue order in `config/queue.yml`:

```yaml
# config/queue.yml
production:
  workers:
    - queues: critical
      threads: 2
      processes: 1
      polling_interval: 0.1
    - queues: default, low
      threads: 3
      processes: 1
      polling_interval: 0.5
```

```ruby
class CriticalJob < ApplicationJob
  queue_as :critical

  def perform
    # High priority work
  end
end

class ReportGenerationJob < ApplicationJob
  queue_as :low

  def perform
    # Can wait
  end
end
```

## Retry Strategy

Use ActiveJob's built-in `retry_on` and `discard_on`:

```ruby
class ImportJob < ApplicationJob
  queue_as :default

  # Retry on specific exceptions with exponential backoff
  retry_on ActiveRecord::Deadlocked, wait: 5.seconds, attempts: 3
  retry_on Net::OpenTimeout, wait: :polynomially_longer, attempts: 5

  # Discard jobs that can't be recovered
  discard_on ActiveJob::DeserializationError

  def perform(data_url)
    # Import logic
  end
end
```

## Error Handling

```ruby
class ProcessPaymentJob < ApplicationJob
  queue_as :default

  # Retry 3 times; block runs after all retries are exhausted
  retry_on PaymentError, wait: 30.seconds, attempts: 3 do |job, error|
    Rails.logger.error("Payment job failed permanently: #{error.message}")

    # Notify admin
    AdminMailer.job_failed(job.arguments, error).deliver_now

    # Store failure record
    FailedPayment.create(
      user_id: job.arguments.first,
      error: error.message
    )
  end

  def perform(user_id, amount)
    user = User.find(user_id)
    PaymentProcessor.charge(user, amount)
  end
end
```

## Batch Processing

```ruby
class BulkEmailJob < ApplicationJob
  queue_as :low

  def perform(user_ids)
    # Process in batches to avoid memory issues
    User.where(id: user_ids).find_each(batch_size: 100) do |user|
      UserMailer.newsletter(user).deliver_now
    end
  end
end

# Alternative: fan out into individual jobs
class BulkEmailDispatchJob < ApplicationJob
  queue_as :default

  def perform(user_ids)
    user_ids.each do |user_id|
      SingleEmailJob.perform_later(user_id)
    end
  end
end
```

## Recurring / Scheduled Jobs

Solid Queue supports recurring tasks via `config/recurring.yml` (no extra gems needed).
In Rails 8, tasks are nested under environment keys (matching ProPro's `config/recurring.yml`):

```yaml
# config/recurring.yml
production:
  clear_solid_queue_finished_jobs:
    command: "SolidQueue::Job.clear_finished_in_batches(sleep_between_batches: 0.3)"
    schedule: every hour at minute 12

  daily_report:
    class: DailyReportJob
    schedule: every day at 6am
    queue: default

  cleanup_old_records:
    class: CleanupJob
    schedule: every Sunday at 2am
    queue: low
```

## Debouncing Jobs

A useful pattern to avoid flooding the queue with duplicate work:

```ruby
class NotifyCourseParticipantsJob < ApplicationJob
  queue_as :default

  def self.debounce_enqueue(course_id)
    return unless course_id

    if Rails.cache.write("course_#{course_id}_notify_queued", true, expires_in: 3.seconds, unless_exist: true)
      set(wait: 3.seconds).perform_later(course_id)
    end
  end

  def perform(course_id)
    course = Course.find_by(id: course_id)
    return unless course

    # Send coalesced notification
  end
end
```

## Job Patterns

Idempotent jobs (safe to run multiple times):

```ruby
class ProcessOrderJob < ApplicationJob
  queue_as :default

  def perform(order_id)
    order = Order.find(order_id)

    # Guard clause: already processed? No-op.
    return if order.processed?

    order.process!
  end
end
```

Concurrency control (Solid Queue built-in):

```ruby
class GenerateReportJob < ApplicationJob
  queue_as :default

  # Limit to 1 concurrent job per user
  limits_concurrency to: 1, key: ->(user_id, _report_type) { "report_user_#{user_id}" }

  def perform(user_id, report_type)
    # Only one report per user at a time
  end
end
```

## Testing

```ruby
# test/jobs/email_sender_job_test.rb
require "test_helper"

class EmailSenderJobTest < ActiveJob::TestCase
  test "sends welcome email" do
    user = create(:user)

    assert_emails 1 do
      EmailSenderJob.perform_now(user.id, :welcome)
    end
  end

  test "enqueues job" do
    user = create(:user)

    assert_enqueued_with(job: EmailSenderJob, args: [user.id, :welcome]) do
      EmailSenderJob.perform_later(user.id, :welcome)
    end
  end

  test "job is enqueued on default queue" do
    assert_equal "default", EmailSenderJob.new.queue_name
  end
end
```

## Monitoring

Solid Queue stores job state in the database. Query directly:

```ruby
# Check pending jobs
SolidQueue::Job.where(finished_at: nil).count

# Check failed jobs
SolidQueue::FailedExecution.count

# Inspect a failed job's error
SolidQueue::FailedExecution.last&.error

# Check scheduled (future) jobs
SolidQueue::ScheduledExecution.count

# Clear failed jobs (use with caution)
SolidQueue::FailedExecution.destroy_all
```

You can also mount the Mission Control dashboard:

```ruby
# config/routes.rb
mount MissionControl::Jobs::Engine, at: "/jobs"
```

## Performance Tips

- Keep jobs small and focused
- Pass IDs, not objects (ActiveJob serializes via GlobalID, but IDs are lighter)
- Use appropriate queue priorities with separate workers
- Set realistic retry limits with `retry_on`
- Monitor failed executions in `solid_queue_failed_executions`
- Scale workers via `JOB_CONCURRENCY` env var and `config/queue.yml`
- Use `limits_concurrency` to prevent thundering herd on shared resources
- Use debouncing (Rails.cache + `set(wait:)`) to coalesce rapid-fire enqueues
