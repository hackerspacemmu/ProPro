require 'test_helper'

class EnrolmentTest < ActiveSupport::TestCase
  setup do
    @user = create(:user, name: 'Global Name')
    @course = create(:course)
  end

  test 'name_override strips surrounding whitespace' do
    enrolment = create(:enrolment, user: @user, course: @course, name_override: '  Course Alias  ')

    assert_equal 'Course Alias', enrolment.name_override
  end

  test 'blank and whitespace-only name_override normalize to nil' do
    enrolment = create(:enrolment, user: @user, course: @course, name_override: '')
    assert_nil enrolment.name_override

    enrolment.update!(name_override: '   ')
    assert_nil enrolment.name_override
  end

  test 'display_name returns name_override when present and falls back to user name' do
    enrolment = create(:enrolment, user: @user, course: @course, name_override: 'Course Alias')
    assert_equal 'Course Alias', enrolment.display_name

    enrolment.update!(name_override: nil)
    assert_equal 'Global Name', enrolment.display_name
  end
end
