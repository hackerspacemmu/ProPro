require 'test_helper'

# groups#show — one group's participant profile (ADR 0022 phase 1). The
# behavior that matters here is scoping/authorization; the presentation is the
# old courses#profile group branch, moved verbatim.
class GroupsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @course = create(:course, :grouped)
    @coordinator = create(:user)
    create(:enrolment, :coordinator, user: @coordinator, course: @course)

    @group = create(:project_group, course: @course, confirmed: true, group_name: 'Smoke Group')
  end

  test 'renders for a coordinator' do
    sign_in @coordinator
    get course_group_path(@course, @group)
    assert_response :success
    assert_select 'h1#group-name', text: 'Smoke Group'
  end

  test '404s on an ungrouped course' do
    ungrouped = create(:course)
    create(:enrolment, :coordinator, user: @coordinator, course: ungrouped)
    group = create(:project_group, course: ungrouped)

    sign_in @coordinator
    get course_group_path(ungrouped, group)
    assert_response :not_found
  end

  test 'a group from another course 404s' do
    other = create(:course, :grouped)
    other_group = create(:project_group, course: other)

    sign_in @coordinator
    get course_group_path(@course, other_group)
    assert_response :not_found
  end

  test 'groups index full-page, HTMX search, and group show render name_override' do
    member = create(:user, name: 'Global Member Name')
    create(:enrolment, user: member, course: @course, name_override: 'Override Member Name')
    create(:project_group_member, user: member, project_group: @group)

    sign_in @coordinator
    get course_groups_path(@course)
    assert_response :success
    assert_includes response.body, 'Override Member Name'
    assert_no_match 'Global Member Name', response.body

    get course_groups_path(@course), headers: { 'HTTP_HX_REQUEST' => 'true' }, params: { search_query: 'Override Member' }
    assert_response :success
    assert_includes response.body, 'Smoke Group'
    assert_includes response.body, 'Override Member Name'

    get course_groups_path(@course), headers: { 'HTTP_HX_REQUEST' => 'true' }, params: { search_query: 'Global Member' }
    assert_response :success
    assert_includes response.body, 'No groups match your current filters.'

    get course_group_path(@course, @group)
    assert_response :success
    assert_includes response.body, 'Override Member Name'
    assert_no_match 'Global Member Name', response.body
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: 'password' }
  end
end
