require 'test_helper'

class GeneralMailerTest < ActionMailer::TestCase
  test 'Project_Status_Updated greets solo student with course name_override' do
    course = create(:course)
    student = create(:user, name: 'Global Student', email_address: 'student@example.com')
    create(:enrolment, user: student, course: course, name_override: 'Course Student Alias')
    lecturer = create(:user, :staff, name: 'Dr. Supervisor')
    lecturer_enr = create(:enrolment, :lecturer, user: lecturer, course: course)
    project = create(:project, course: course, owner: student, supervisor_enrolment: lecturer_enr, status: :approved)
    create(:project_instance, project: project, supervisor_enrolment: lecturer_enr, created_by: student, status: :approved, title: 'My Project')

    email = GeneralMailer.with(
      course: course,
      project: project,
      supervisor_name: lecturer.name
    ).Project_Status_Updated

    assert_includes email.text_part.body.to_s, 'Hi, Course Student Alias'
    assert_not_includes email.text_part.body.to_s, 'Global Student'
  end

  test 'New_Student_Submission uses provided owner_name' do
    course = create(:course)
    student = create(:user, name: 'Global Student')
    lecturer = create(:user, :staff, name: 'Dr. Supervisor')
    lecturer_enr = create(:enrolment, :lecturer, user: lecturer, course: course)
    project = create(:project, course: course, owner: student, supervisor_enrolment: lecturer_enr)
    create(:project_instance, project: project, supervisor_enrolment: lecturer_enr, created_by: student, title: 'My Project')

    email = GeneralMailer.with(
      supervisor_name: lecturer.name,
      owner_name: 'Course Student Alias',
      course: course,
      project: project
    ).New_Student_Submission

    assert_includes email.text_part.body.to_s, 'by Course Student Alias'
    assert_not_includes email.text_part.body.to_s, 'Global Student'
  end

  test 'Project_Comment_Notification uses provided recipient and commenter_name' do
    course = create(:course)
    student = create(:user, name: 'Global Student', email_address: 'student@example.com')
    lecturer = create(:user, :staff, name: 'Dr. Supervisor')
    lecturer_enr = create(:enrolment, :lecturer, user: lecturer, course: course)
    project = create(:project, course: course, owner: student, supervisor_enrolment: lecturer_enr)
    create(:project_instance, project: project, supervisor_enrolment: lecturer_enr, created_by: student, title: 'My Project')

    email = GeneralMailer.with(
      email_address: student.email_address,
      recipient: 'Course Recipient Alias',
      commenter_name: 'Course Commenter Alias',
      comment_snippet: 'Great progress',
      course: course,
      project: project
    ).Project_Comment_Notification

    body = email.text_part.body.to_s
    assert_includes body, 'Hi, Course Recipient Alias'
    assert_includes body, 'Course Commenter Alias commented on your project'
  end
end
