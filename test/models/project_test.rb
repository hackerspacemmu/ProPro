require 'test_helper'

class ProjectTest < ActiveSupport::TestCase
  setup do
    @course           = create(:course)
    @student          = create(:user)
    @lecturer         = create(:user)
    @student_enrolment  = create(:enrolment, :student, user: @student, course: @course)
    @lecturer_enrolment = create(:enrolment, :lecturer, user: @lecturer, course: @course)
    @project          = create(:project, course: @course, owner: @student, supervisor_enrolment: @lecturer_enrolment)
    @instance         = create(:project_instance, project: @project, supervisor_enrolment: @lecturer_enrolment, created_by: @student, version: 1)
  end

  test 'instance_to_edit returns new instance when project is rejected' do
    @project.update_column(:status, :rejected)

    result = @project.instance_to_edit(created_by: @student, has_supervisor_comment: false)

    assert result.new_record?
    assert_equal 2, result.version
  end

  test 'instance_to_edit returns new instance when project is redo' do
    @project.update_column(:status, :redo)

    result = @project.instance_to_edit(created_by: @student, has_supervisor_comment: false)

    assert result.new_record?
    assert_equal 2, result.version
  end

  test 'instance_to_edit returns new instance when pending with supervisor comment' do
    @project.update_column(:status, :pending)

    result = @project.instance_to_edit(created_by: @student, has_supervisor_comment: true)

    assert result.new_record?
    assert_equal 2, result.version
  end

  test 'instance_to_edit returns existing instance when pending with no supervisor comment' do
    @project.update_column(:status, :pending)

    result = @project.instance_to_edit(created_by: @student, has_supervisor_comment: false)

    assert_not result.new_record?
    assert_equal @instance, result
  end

  test 'owner_name returns override for solo student project with and without map' do
    @student.update!(name: 'Global Student')
    @student_enrolment.update!(name_override: 'Course Student Alias')

    assert_equal 'Course Student Alias', @project.owner_name
    assert_equal 'Course Student Alias', @project.owner_name({ @student.id => 'Course Student Alias' })
    assert_equal 'Global Student', @project.owner_name({})
  end

  test 'owner_name returns group_name for grouped project' do
    grouped_course = create(:course, :grouped)
    group = create(:project_group, course: grouped_course, group_name: 'Team Alpha')
    lecturer_enr = create(:enrolment, :lecturer, user: @lecturer, course: grouped_course)
    group_project = create(:project, course: grouped_course, owner: group, owner_type: 'ProjectGroup', supervisor_enrolment: lecturer_enr)

    assert_equal 'Team Alpha', group_project.owner_name
    assert_equal 'Team Alpha', group_project.owner_name({})
  end
end
