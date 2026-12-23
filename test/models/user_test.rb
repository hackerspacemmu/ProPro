require 'test_helper'

class UserTest < ActiveSupport::TestCase
  setup do
    @user = create(:user, name: 'Global Name')
    @course_a = create(:course)
    @course_b = create(:course)
  end

  test 'display_name_in returns override for the given course' do
    create(:enrolment, user: @user, course: @course_a, name_override: 'Alias A')

    assert_equal 'Alias A', @user.display_name_in(@course_a)
  end

  test 'display_name_in ignores overrides from other courses' do
    create(:enrolment, user: @user, course: @course_a, name_override: 'Alias A')
    create(:enrolment, user: @user, course: @course_b, name_override: nil)

    assert_equal 'Global Name', @user.display_name_in(@course_b)
  end

  test 'display_name_in falls back to global name when course is nil or user is unenrolled' do
    create(:enrolment, user: @user, course: @course_a, name_override: 'Alias A')

    assert_equal 'Global Name', @user.display_name_in(nil)
    assert_equal 'Global Name', @user.display_name_in(@course_b)
  end

  test 'display_name_in uses preloaded enrolments without extra queries' do
    create(:enrolment, user: @user, course: @course_a, name_override: 'Alias A')
    reloaded = User.includes(:enrolments).find(@user.id)

    assert reloaded.enrolments.loaded?

    queries = []
    callback = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] unless payload[:name] == 'SCHEMA'
    end

    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
      assert_equal 'Alias A', reloaded.display_name_in(@course_a)
      assert_equal 'Global Name', reloaded.display_name_in(@course_b)
    end

    assert_empty queries, "Expected zero SQL queries, got: #{queries.inspect}"
  end
end
