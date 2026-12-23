require 'test_helper'

class ProjectGroupsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @course = create(:course, :grouped, grouping_enabled: true, grouping_open: true, group_min: 1, group_max: 3)
    @coordinator = create(:user, :staff)
    create(:enrolment, :coordinator, user: @coordinator, course: @course)

    @leader = create(:user, name: 'Global Leader')
    create(:enrolment, user: @leader, course: @course, name_override: 'Leader Alias')

    @member = create(:user, name: 'Global Member')
    create(:enrolment, user: @member, course: @course, name_override: 'Member Alias')

    @ungrouped_a = create(:user, name: 'Zed Global')
    create(:enrolment, user: @ungrouped_a, course: @course, name_override: 'Alpha Ungrouped')

    @ungrouped_b = create(:user, name: 'Aaron Global')
    create(:enrolment, user: @ungrouped_b, course: @course, name_override: 'Zulu Ungrouped')

    @group = create(:project_group, course: @course, group_name: 'G001', leader_id: @leader.id)
    create(:project_group_member, user: @leader, project_group: @group)
    create(:project_group_member, user: @member, project_group: @group)
  end

  test 'index displays name_override for group members and sorts ungrouped students by override' do
    sign_in @leader
    get course_project_groups_path(@course)
    assert_response :success

    assert_includes response.body, 'Leader Alias'
    assert_includes response.body, 'Member Alias'
    assert_includes response.body, 'Alpha Ungrouped'
    assert_includes response.body, 'Zulu Ungrouped'
    assert_no_match 'Global Leader', response.body
    assert_no_match 'Global Member', response.body
    assert response.body.index('Alpha Ungrouped') < response.body.index('Zulu Ungrouped')
  end

  test 'promote_leader flash notice uses course name_override' do
    sign_in @leader
    patch promote_leader_course_project_group_path(@course, @group), params: { user_id: @member.id }

    assert_redirected_to course_project_groups_path(@course)
    assert_equal 'Member Alias is now the group leader.', flash[:notice]
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: 'password' }
  end
end
