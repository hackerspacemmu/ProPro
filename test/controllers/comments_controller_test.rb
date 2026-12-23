require 'test_helper'

class CommentsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @course = create(:course)
    @student = create(:user, name: 'Global Student Name')
    create(:enrolment, :student, user: @student, course: @course, name_override: 'Course Student Alias')

    @lecturer = create(:user, :staff, name: 'Dr. Supervisor')
    @lecturer_enr = create(:enrolment, :lecturer, user: @lecturer, course: @course)

    @project = create(:project, course: @course, owner: @student, supervisor_enrolment: @lecturer_enr)
    @instance = create(:project_instance, project: @project, supervisor_enrolment: @lecturer_enr, created_by: @student)
  end

  test 'student comment notifies supervisor with course name_override as commenter_name' do
    sign_in @student

    assert_enqueued_jobs 1, only: ActionMailer::MailDeliveryJob do
      post comments_path, params: {
        comment: { source_type: 'ProjectInstance', source_id: @instance.id, user_comment: 'Question about scope' }
      }
    end

    job = enqueued_jobs.last
    assert_equal 'Project_Comment_Notification', job[:args][1]
    params_arg = job[:args][3]['params']
    assert_equal 'Course Student Alias', params_arg['commenter_name']
    assert_equal 'Dr. Supervisor', params_arg['recipient']
  end

  test 'supervisor reply notifies student with course name_override as recipient' do
    sign_in @lecturer

    assert_enqueued_jobs 1, only: ActionMailer::MailDeliveryJob do
      post comments_path, params: {
        comment: { source_type: 'ProjectInstance', source_id: @instance.id, user_comment: 'Looks great' }
      }
    end

    job = enqueued_jobs.last
    params_arg = job[:args][3]['params']
    assert_equal 'Course Student Alias', params_arg['recipient']
    assert_equal 'Dr. Supervisor', params_arg['commenter_name']
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: 'password' }
  end
end
