require 'test_helper'
require 'minitest/mock'

class CoursesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @course = create(:course)
    @coordinator_user = create(:user)
    @coordinator_enrolment = create(:enrolment, :coordinator, user: @coordinator_user, course: @course)

    @lecturer_user = create(:user, :staff)
    @lecturer_enrolment = create(:enrolment, :lecturer, user: @lecturer_user, course: @course)

    @student_user = create(:user)
    @student_enrolment = create(:enrolment, user: @student_user, course: @course)
  end

  test 'show renders successfully for coordinator' do
    @course.update!(grouped: true)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: @course)
    sign_in @coordinator_user
    get course_path(@course)
    assert_response :success
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Overview'
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Topics'
    assert_select 'nav[data-testid="content-tabs"] a', text: 'People'
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Groups'
    assert_select 'nav[data-testid="content-tabs"] a[aria-current="page"]', text: 'Overview'
  end

  test 'show renders successfully for lecturer' do
    sign_in @lecturer_user
    get course_path(@course)
    assert_response :success
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Overview'
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Topics'
  end

  test 'show renders successfully for student' do
    sign_in @student_user
    get course_path(@course)
    assert_response :success
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Overview'
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Topics'
    assert_select 'nav[data-testid="content-tabs"] a', text: 'People'
  end

  test 'show displays pending proposals in overview tab' do
    sign_in @coordinator_user
    supervisor_enrolment = @coordinator_enrolment
    pending_project = create(:project, course: @course, supervisor_enrolment: supervisor_enrolment, status: :pending)
    create(:project_instance, project: pending_project, supervisor_enrolment: supervisor_enrolment, created_by: @student_user, status: :pending, title: 'Test Proposal')

    get course_path(@course)
    assert_response :success
    assert_select 'h2', text: 'Pending Proposals'
  end

  test 'show settings link uses settings_course_path' do
    sign_in @coordinator_user
    get course_path(@course)
    assert_response :success
    assert_select 'a[href=?]', settings_course_path(@course)
  end

  test 'show diff: latest project version compares against the previous version' do
    field = create(:project_template_field, project_template: @course.project_template, field_type: :textarea)
    project = create(:project, course: @course, supervisor_enrolment: @coordinator_enrolment, status: :pending)
    v1 = create(:project_instance, project: project, supervisor_enrolment: @coordinator_enrolment, created_by: @student_user, version: 1, status: :pending, title: 'First Draft')
    v1.project_instance_fields.create!(project_template_field_id: field.id, value: 'First draft')
    v2 = create(:project_instance, project: project, supervisor_enrolment: @coordinator_enrolment, created_by: @student_user, version: 2, status: :pending, title: 'Polished Draft')
    v2.project_instance_fields.create!(project_template_field_id: field.id, value: 'Polished draft')

    sign_in @coordinator_user
    get course_project_path(@course, project)

    assert_response :success
    assert_match 'Version 1', response.body
    assert_match 'Version 2 (Latest)', response.body
    assert_no_match 'Only one version exists', response.body
  end

  test 'show diff: single-version project keeps the empty compare state' do
    project = create(:project, course: @course, supervisor_enrolment: @coordinator_enrolment, status: :pending)
    create(:project_instance, project: project, supervisor_enrolment: @coordinator_enrolment, created_by: @student_user, version: 1, status: :pending, title: 'Solo')

    sign_in @coordinator_user
    get course_project_path(@course, project)

    assert_response :success
    assert_match 'Only one version exists', response.body
  end

  test 'show displays course description in project details' do
    @course.update!(course_description: 'My test description')
    sign_in @student_user
    get course_path(@course)
    assert_response :success
    assert_includes response.body, 'My test description'
  end

  test 'show renders People and Groups tabs on a grouped course' do
    grouped_course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: grouped_course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: grouped_course)
    create(:enrolment, user: @student_user, course: grouped_course)
    sign_in @student_user
    get course_path(grouped_course)
    assert_response :success

    assert_select 'nav[data-testid="content-tabs"] a', count: 4
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Groups'
    get course_people_path(grouped_course)
    assert_response :success
    assert_select 'section', text: /Students/
  end

  test 'show hides the Groups tab on a non-grouped (solo) course even with 3+ staff' do
    create(:enrolment, :lecturer, user: create(:user, :staff), course: @course)
    sign_in @student_user
    get course_path(@course)
    assert_response :success
    assert_select 'nav[data-testid="content-tabs"] a', text: 'Groups', count: 0
    assert_select 'nav[data-testid="content-tabs"] a', count: 3
  end

  test 'show renders supervisor capacity only for non-solo courses' do
    course = create(:course)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    lecturer_a = create(:user, :staff)
    lecturer_b = create(:user, :staff)
    create(:enrolment, :lecturer, user: lecturer_a, course: course)
    create(:enrolment, :lecturer, user: lecturer_b, course: course)

    sign_in @coordinator_user
    get course_people_path(course)
    assert_response :success
    assert_match %r{0/5}, response.body
  end

  test 'show omits the capacity bar for an excluded lecturer (effective cap zero)' do
    course = create(:course)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    lecturer_a = create(:user, :staff)
    lecturer_b = create(:user, :staff)
    create(:enrolment, :lecturer, user: lecturer_a, course: course)
    create(:enrolment, :lecturer, user: lecturer_b, course: course)
    course.enrolments.find_by(user: lecturer_a).update!(supervisor_capacity_excluded: true)

    sign_in @coordinator_user
    get course_people_path(course)
    assert_response :success
    assert_no_match %r{0/0}, response.body

    excluded_link = css_select("a[href=\"#{course_lecturer_path(course, lecturer_a)}\"]").first
    assert_not_nil excluded_link
    assert_includes excluded_link['class'], 'text-on-surface-disabled'
    assert_select 'div.opacity-60', count: 1

    active_link = css_select("a[href=\"#{course_lecturer_path(course, lecturer_b)}\"]").first
    assert_not_nil active_link
    assert_includes active_link['class'], 'text-on-surface'
    assert_not_includes active_link['class'], 'text-on-surface-disabled'
  end

  test 'people tab sorts lecturers by remaining capacity, ties by name, excluded last' do
    course = create(:course)
    coordinator = create(:user)
    create(:enrolment, :coordinator, user: coordinator, course: course)

    # Created deliberately out of display order.
    zoe = create(:user, :staff, name: 'Zoe Zebra')
    anna = create(:user, :staff, name: 'Anna Apple')
    bob = create(:user, :staff, name: 'Bob Banana')
    mike = create(:user, :staff, name: 'Mike Mango')
    carl = create(:user, :staff, name: 'Carl Cherry')
    alice = create(:user, :staff, name: 'Alice Apricot')

    create(:enrolment, :lecturer, user: zoe, course: course)
    create(:enrolment, :lecturer, user: anna, course: course)
    bob_enrolment = create(:enrolment, :lecturer, user: bob, course: course)
    mike_enrolment = create(:enrolment, :lecturer, user: mike, course: course)
    carl_enrolment = create(:enrolment, :lecturer, user: carl, course: course)
    alice_enrolment = create(:enrolment, :lecturer, user: alice, course: course)

    # Base cap is 5 (auto-calculate off): Bob 8 left, Anna and Zoe 5 left each
    # (tie → name), Mike 6 approved against a cap of 5 → -1 (sinks to the
    # bottom of the counted group), Alice and Carl excluded (bottom, by name).
    bob_enrolment.update!(supervisor_capacity_offset: 3)
    6.times { create(:project, course: course, supervisor_enrolment: mike_enrolment, status: :approved) }
    [carl_enrolment, alice_enrolment].each { |enrolment| enrolment.update!(supervisor_capacity_excluded: true) }

    sign_in coordinator
    get course_people_path(course)
    assert_response :success

    names = ['Zoe Zebra', 'Anna Apple', 'Bob Banana', 'Mike Mango', 'Carl Cherry', 'Alice Apricot']
    order = response.body.scan(/title="(#{names.join('|')})"/).flatten
    assert_equal ['Bob Banana', 'Anna Apple', 'Zoe Zebra', 'Mike Mango', 'Alice Apricot', 'Carl Cherry'], order
  end

  test 'people tab leaves solo-supervisor lecturers in the association order' do
    course = create(:course)
    zed = create(:user, :staff, name: 'Zed Lower')
    ada = create(:user, :staff, name: 'Ada Upper')
    create(:enrolment, :lecturer, user: zed, course: course)
    ada_enrolment = create(:enrolment, :lecturer, user: ada, course: course)
    # Capacity order would be the reverse of the association's own order.
    ada_enrolment.update!(supervisor_capacity_offset: 5)
    assert course.solo_supervisor?

    sign_in zed
    get course_people_path(course)
    assert_response :success

    expected = course.lecturers.reload.map(&:name)
    order = response.body.scan(/title="(Zed Lower|Ada Upper)"/).flatten
    assert_equal expected, order
  end

  test 'people tab keeps pending text muted even when pending exceeds capacity' do
    course = create(:course)
    coordinator = create(:user)
    create(:enrolment, :coordinator, user: coordinator, course: course)
    lecturer = create(:user, :staff, name: 'Pat Pending')
    enrolment = create(:enrolment, :lecturer, user: lecturer, course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)
    6.times { create(:project, course: course, supervisor_enrolment: enrolment, status: :pending) }

    sign_in coordinator
    get course_people_path(course)
    assert_response :success
    assert_select 'p.text-on-surface-muted', text: /6 pending/
    assert_select 'p.text-error', count: 0
  end

  test 'groups tab renders the supervisor filter select for non-solo courses' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)

    sign_in @coordinator_user
    get course_groups_path(course)
    assert_response :success
    assert_select 'select#lecturer-filter[name="lecturer_filter"]', count: 1
    assert_includes response.body, 'All Supervisors'
  end

  test 'groups tab omits the supervisor filter for solo-supervisor courses' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)

    sign_in @coordinator_user
    get course_groups_path(course)
    assert_response :success
    assert_select 'select#lecturer-filter', count: 0
  end

  test 'htmx groups request filters by lecturer' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    target_lecturer = create(:user, :staff)
    target_enrolment = create(:enrolment, :lecturer, user: target_lecturer, course: course)
    other_lecturer = create(:user, :staff)
    other_enrolment = create(:enrolment, :lecturer, user: other_lecturer, course: course)

    target_group = create(:project_group, course: course, confirmed: true, group_name: 'Target Group')
    other_group = create(:project_group, course: course, confirmed: true, group_name: 'Other Group')
    create(:project, course: course, owner: target_group, owner_type: 'ProjectGroup', supervisor_enrolment: target_enrolment)
    create(:project, course: course, owner: other_group, owner_type: 'ProjectGroup', supervisor_enrolment: other_enrolment)

    sign_in @coordinator_user
    get course_groups_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { lecturer_filter: target_lecturer.id.to_s }
    assert_response :success
    assert_includes response.body, 'Target Group'
    assert_no_match 'Other Group', response.body
  end

  test 'groups tab shows confirmed and draft groups' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)
    create(:project_group, course: course, confirmed: true, group_name: 'Visible Group')
    create(:project_group, course: course, confirmed: false, group_name: 'Draft Group')

    sign_in @coordinator_user
    get course_groups_path(course)
    assert_response :success
    assert_match 'Visible Group', response.body
    assert_match 'Draft Group', response.body
  end

  test 'htmx students search reuses filtered_student_list' do
    sign_in @coordinator_user
    get course_people_path(@course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                     params: { search_query: @student_user.name[0..3] }
    assert_response :success
    assert_includes response.body, 'id="students-table-container"'
    assert_match ERB::Util.html_escape(@student_user.name), response.body
  end

  test 'htmx groups section renders confirmed and draft groups' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    create(:project_group, course: course, confirmed: true, group_name: 'Visible Group')
    create(:project_group, course: course, confirmed: false, group_name: 'Draft Group')

    sign_in @coordinator_user
    get course_groups_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_match 'Visible Group', response.body
    assert_match 'Draft Group', response.body
  end

  test 'group name links to the group profile page' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)
    group = create(:project_group, course: course, confirmed: true, group_name: 'Link Me')

    sign_in @coordinator_user
    get course_groups_path(course)
    assert_response :success
    assert_select 'a[href=?]', course_group_path(course, group.id), text: 'Link Me'
  end

  test 'student group cell links to the group profile page' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)
    group = create(:project_group, course: course, confirmed: true, group_name: 'Student Group')
    create(:project_group_member, user: @student_user, project_group: group)
    create(:enrolment, user: @student_user, course: course)

    sign_in @coordinator_user
    get course_people_path(course)
    assert_response :success
    assert_select 'a[href=?]', course_group_path(course, group.id)
  end

  test 'lecturers link to their lecturers/show profile and show pending left of capacity' do
    course = create(:course)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    lecturer_a = create(:user, :staff)
    lecturer_a_enrolment = create(:enrolment, :lecturer, user: lecturer_a, course: course)
    create(:enrolment, :lecturer, user: create(:user, :staff), course: course)

    project = create(:project, course: course, supervisor_enrolment: lecturer_a_enrolment, status: :pending)
    create(:project_instance, project: project, supervisor_enrolment: lecturer_a_enrolment, status: :pending)

    sign_in @coordinator_user
    get course_people_path(course)
    assert_response :success
    assert_select 'a[href=?]', course_lecturer_path(course, lecturer_a)
    assert_match '1 pending', response.body
  end

  test 'invited students get the resend-invite envelope' do
    invited_user = create(:user, has_registered: false)
    create(:enrolment, user: invited_user, course: @course)

    sign_in @coordinator_user
    get course_people_path(@course)
    assert_response :success
    assert_match %r{action="/user/\d+/resend_invite"}, response.body
  end

  test 'email action is the GeneralMailer invite resend, never a mailto' do
    invited_user = create(:user, has_registered: false)
    create(:enrolment, user: invited_user, course: @course)

    sign_in @coordinator_user
    get course_people_path(@course)
    assert_response :success
    assert_includes response.body, 'Resend invitation email'
    assert_no_match 'Email student', response.body
    assert_no_match 'mailto:', response.body
  end

  test 'students get no actions dropdown (read-only table)' do
    sign_in @student_user
    get course_people_path(@course)
    assert_response :success
    assert_no_match 'data-students-select-target="actions"', response.body
    assert_no_match 'Resend invitation email', response.body
  end

  test 'lecturers get no actions dropdown (read-only table)' do
    sign_in @lecturer_user
    get course_people_path(@course)
    assert_response :success
    assert_no_match 'data-students-select-target="actions"', response.body
    assert_no_match 'Resend invitation email', response.body
  end

  test 'legacy fullpage participants route is removed' do
    get "/courses/#{@course.id}/participants"
    assert_response :not_found
  end

  test 'groups route 404s on an ungrouped course' do
    sign_in @coordinator_user
    get course_groups_path(@course)
    assert_response :not_found
  end

  test 'the new tab routes enforce the same authorization as courses#show' do
    outsider = create(:user)
    group = create(:project_group, course: @course)
    sign_in outsider

    [course_path(@course), course_topics_path(@course),
     course_people_path(@course), course_groups_path(@course),
     course_person_path(@course, @student_user), course_group_path(@course, group)].each do |path|
      get path
      assert_redirected_to dashboard_path, "#{path} must deny a non-enrolled user"
      assert_equal 'You are not authorized to view this page.', flash[:alert]
    end
  end

  test 'htmx topics request renders supervisor groups for the scoped topic list' do
    course, alice, bob = build_topic_directory_course
    create_topic_on(course, alice, 'Alice Approved Topic', :approved)
    create_topic_on(course, bob, 'Bob Approved Topic', :approved)

    sign_in @coordinator_user
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, 'id="topics-by-supervisor-container"'
    assert_includes response.body, 'Alice Lecturer'
    assert_includes response.body, 'Bob Lecturer'
    assert_includes response.body, 'Alice Approved Topic'
    assert_includes response.body, 'Bob Approved Topic'
    assert_no_match '(You)', response.body
  end

  test 'coordinator sees all statuses across supervisors in the topics directory' do
    course, alice, bob = build_topic_directory_course
    create_topic_on(course, alice, 'Alice Approved Topic', :approved)
    create_topic_on(course, alice, 'Alice Pending Topic', :pending)
    create_topic_on(course, bob, 'Bob Pending Topic', :pending)

    sign_in @coordinator_user
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, 'Alice Approved Topic'
    assert_includes response.body, 'Alice Pending Topic'
    assert_includes response.body, 'Bob Pending Topic'
  end

  test 'lecturer sees own topics of any status and others approved only in the topics directory' do
    course, alice, bob = build_topic_directory_course
    create_topic_on(course, alice, 'Alice Approved Topic', :approved)
    create_topic_on(course, alice, 'Alice Pending Topic', :pending)
    create_topic_on(course, bob, 'Bob Approved Topic', :approved)
    create_topic_on(course, bob, 'Bob Pending Topic', :pending)

    sign_in alice
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, 'Alice Approved Topic'
    assert_includes response.body, 'Alice Pending Topic'
    assert_includes response.body, 'Bob Approved Topic'
    assert_no_match 'Bob Pending Topic', response.body
  end

  test 'student sees approved topics only in the topics directory' do
    course, alice, bob = build_topic_directory_course
    create(:enrolment, user: @student_user, course: course)
    create_topic_on(course, alice, 'Alice Approved Topic', :approved)
    create_topic_on(course, alice, 'Alice Pending Topic', :pending)
    create_topic_on(course, bob, 'Bob Approved Topic', :approved)
    create_topic_on(course, bob, 'Bob Pending Topic', :pending)

    sign_in @student_user
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, 'Alice Approved Topic'
    assert_includes response.body, 'Bob Approved Topic'
    assert_no_match 'Alice Pending Topic', response.body
    assert_no_match 'Bob Pending Topic', response.body
  end

  test 'supervisor filter shows only the selected supervisor group' do
    course, alice, bob = build_topic_directory_course
    create_topic_on(course, alice, 'Alice Approved Topic', :approved)
    create_topic_on(course, bob, 'Bob Approved Topic', :approved)

    sign_in @coordinator_user
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { topic_filter: alice.id.to_s }
    assert_response :success
    assert_includes response.body, 'Alice Approved Topic'
    assert_includes response.body, 'Alice Lecturer'
    assert_no_match 'Bob Approved Topic', response.body
    assert_no_match 'Bob Lecturer', response.body
  end

  test 'topics search matches topics by title and by supervisor name, case-insensitively' do
    course, alice, bob = build_topic_directory_course
    create_topic_on(course, alice, 'Machine Learning Basics', :approved)
    create_topic_on(course, bob, 'Neural Networks', :approved)

    sign_in @coordinator_user

    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { search_query: 'machine' }
    assert_response :success
    assert_includes response.body, 'Machine Learning Basics'
    assert_no_match 'Neural Networks', response.body

    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { search_query: 'bob' }
    assert_response :success
    assert_includes response.body, 'Neural Networks'
    assert_no_match 'Machine Learning Basics', response.body
  end

  test 'zero-topic supervisors still render as groups when unfiltered' do
    course, alice, = build_topic_directory_course
    create_topic_on(course, alice, 'Alice Approved Topic', :approved)

    sign_in @coordinator_user
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, 'Alice Approved Topic'
    assert_includes response.body, 'Bob Lecturer'
  end

  test 'pinned (You) group renders first for the viewing lecturer' do
    course, alice, bob = build_topic_directory_course
    create_topic_on(course, alice, 'Alice Approved Topic', :approved)
    create_topic_on(course, bob, 'Bob Approved Topic', :approved)

    sign_in alice
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, '(You)'
    assert response.body.index('Alice Approved Topic') < response.body.index('Bob Approved Topic')
  end

  test 'available badge: approved-unclaimed row says Available, approved-claimed keeps Approved' do
    course, alice, bob = build_topic_directory_course
    claimed_topic = create_topic_on(course, alice, 'Claimed Topic', :approved)
    create_topic_on(course, alice, 'Free Topic', :approved)
    bob_enrolment = course.enrolments.find_by(user: bob, role: :lecturer)
    project = create(:project, course: course, supervisor_enrolment: bob_enrolment)
    create(:project_instance, project: project, supervisor_enrolment: bob_enrolment, source_topic: claimed_topic, status: :approved)

    sign_in @coordinator_user
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_match(/Claimed Topic[\s\S]*?Approved/, response.body)
    assert_match(/Free Topic[\s\S]*?Available/, response.body)
  end

  test 'topics tab renders the search pill, supervisor filter, and collapse-all control' do
    course, alice, = build_topic_directory_course
    create_topic_on(course, alice, 'Alice Approved Topic', :approved)

    sign_in @coordinator_user
    get course_topics_path(course)
    assert_response :success
    assert_select 'select#topic-filter option', count: 3
    assert_select 'select#topic-filter option[value="all"]', count: 1
    assert_select 'input#topic-search[data-search-shortcut-target]', count: 1
    assert_includes response.body, 'Search supervisors or topics'
    assert_includes response.body, 'Collapse all'
  end

  # --- Empty vs no-matches (ADR 0018) -------------------------------------
  #
  # Every no-matches test asserts the *absence* of the genuinely-empty copy as
  # well. That negative assertion is the regression guard: before the split, a
  # search or supervisor filter that matched nothing fell through to the
  # "nothing has ever existed here" branch and made a false claim about the
  # course.

  test 'groups table reports an empty course when no groups exist' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)

    sign_in @coordinator_user
    get course_groups_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, 'No groups have been created yet.'
    assert_no_match 'No groups match your current filters.', response.body
  end

  test 'groups table reports no matches when a search empties the list' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    create(:project_group, course: course, confirmed: true, group_name: 'Alpha Group')

    sign_in @coordinator_user
    get course_groups_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { search_query: 'zzzznomatch' }
    assert_response :success
    assert_includes response.body, 'No groups match your current filters.'
    assert_includes response.body, 'Try adjusting your search or filters.'
    assert_no_match 'No groups have been created yet.', response.body
  end

  test 'groups table reports no matches when a status filter empties the list' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    create(:project_group, course: course, confirmed: true, group_name: 'Alpha Group')

    sign_in @coordinator_user
    get course_groups_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { status_filter: 'approved' }
    assert_response :success
    assert_includes response.body, 'No groups match your current filters.'
    assert_no_match 'No groups have been created yet.', response.body
    # the pre-split per-filter copy is gone; one generic message serves every filter
    assert_no_match 'No groups found with', response.body
  end

  test 'groups table reports no matches when a supervisor filter empties the list' do
    course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    idle_lecturer = create(:user, :staff)
    create(:enrolment, :lecturer, user: idle_lecturer, course: course)
    create(:project_group, course: course, confirmed: true, group_name: 'Alpha Group')

    sign_in @coordinator_user
    get course_groups_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { lecturer_filter: idle_lecturer.id.to_s }
    assert_response :success
    assert_includes response.body, 'No groups match your current filters.'
    assert_no_match 'No groups have been created yet.', response.body
  end

  test 'students table reports an empty course when no students are enrolled' do
    course = create(:course)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)

    sign_in @coordinator_user
    get course_people_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, 'No students have been enrolled yet.'
    assert_no_match 'No students match your current filters.', response.body
  end

  test 'students table reports no matches when a search empties the list' do
    sign_in @coordinator_user
    get course_people_path(@course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                     params: { search_query: 'zzzznomatch' }
    assert_response :success
    assert_includes response.body, 'No students match your current filters.'
    assert_includes response.body, 'Try adjusting your search or filters.'
    assert_no_match 'No students have been enrolled yet.', response.body
  end

  test 'topics directory reports an empty course when it has no lecturers' do
    course = create(:course)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)

    sign_in @coordinator_user
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' }
    assert_response :success
    assert_includes response.body, 'No topics are currently available.'
    assert_no_match 'No topics match your current filters.', response.body
  end

  test 'topics directory reports no matches when a search empties every group' do
    course, alice, = build_topic_directory_course
    create_topic_on(course, alice, 'Machine Learning Basics', :approved)

    sign_in @coordinator_user
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { search_query: 'zzzznomatch' }
    assert_response :success
    assert_includes response.body, 'No topics match your current filters.'
    assert_includes response.body, 'Try adjusting your search or filters.'
    assert_no_match 'No topics are currently available.', response.body
  end

  test 'topics a student scope hides is an empty state, never a filter miss' do
    course, alice, = build_topic_directory_course
    create_topic_on(course, alice, 'Unapproved Topic', :pending)

    student = create(:user)
    create(:enrolment, user: student, course: course)
    sign_in student

    # The draft is outside a student's policy scope, so the *unfiltered* list is
    # empty. With a search active the groups are dropped and the empty branch
    # fires — it must read as "nothing to show you", not as a filter miss, since
    # the base is the policy-scoped list (ADR 0018).
    get course_topics_path(course), headers: { 'HTTP_HX_REQUEST' => 'true' },
                                    params: { search_query: 'anything' }
    assert_response :success
    assert_includes response.body, 'No topics are currently available.'
    assert_no_match 'No topics match your current filters.', response.body
  end

  test 'handle_add_students imports solo and grouped CSVs and flashes ImportError' do
    sign_in @coordinator_user

    solo_csv = Tempfile.new(['students', '.csv'])
    solo_csv.write("Last name,ID number,Email address\nSolo Alias,S-501,solo.import@example.com\n")
    solo_csv.rewind
    post handle_add_students_course_path(@course), params: { csv_file: Rack::Test::UploadedFile.new(solo_csv.path, 'text/csv') }
    assert_redirected_to course_path(@course)
    imported = User.find_by!(email_address: 'solo.import@example.com')
    assert_equal 'Solo Alias', imported.enrolments.find_by!(course: @course).name_override

    grouped_course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: grouped_course)
    grouped_csv = Tempfile.new(['grouped', '.csv'])
    grouped_csv.write("Group,Last name,ID number,Email address\nTeam One,Grouped Alias,S-601,grouped.import@example.com\n")
    grouped_csv.rewind
    post handle_add_students_course_path(grouped_course), params: { csv_file: Rack::Test::UploadedFile.new(grouped_csv.path, 'text/csv') }
    assert_redirected_to course_path(grouped_course)
    grouped_user = User.find_by!(email_address: 'grouped.import@example.com')
    assert_equal 'Grouped Alias', grouped_user.enrolments.find_by!(course: grouped_course).name_override

    bad_csv = Tempfile.new(['bad', '.csv'])
    bad_csv.write("Wrong,Headers\n1,2\n")
    bad_csv.rewind
    post handle_add_students_course_path(@course),
         params: { csv_file: Rack::Test::UploadedFile.new(bad_csv.path, 'text/csv') },
         headers: { 'HTTP_REFERER' => course_people_url(@course) }
    assert_redirected_to course_people_url(@course)
    follow_redirect!
    assert_response :success
    assert_select '#flash', text: /CSV file missing required headers/
  ensure
    solo_csv&.close!
    grouped_csv&.close!
    bad_csv&.close!
  end

  test 'handle_add_students does not swallow unexpected StandardError' do
    sign_in @coordinator_user
    csv = Tempfile.new(['boom', '.csv'])
    csv.write("Last name,ID number,Email address\nAlice,S-1,alice@example.com\n")
    csv.rewind

    StudentCsvImporter.stub(:call, ->(*) { raise NoMethodError, 'unexpected bug' }) do
      assert_raises(NoMethodError) do
        post handle_add_students_course_path(@course), params: { csv_file: Rack::Test::UploadedFile.new(csv.path, 'text/csv') }
      end
    end
  ensure
    csv&.close!
  end

  test 'export_csv uses name_override, falls back to user name, and sanitizes formula-injection prefixes' do
    @student_user.update!(name: 'Global Solo Name', instid: '12345')
    @student_enrolment.update!(name_override: '=CMD|calc')
    other_student = create(:user, name: 'Alice Smith', instid: '67890')
    create(:enrolment, user: other_student, course: @course, name_override: nil)

    extra_field = create(:project_template_field, project_template: @course.project_template, label: '+Header', field_type: :shorttext, applicable_to: :both)
    project = create(:project, course: @course, owner: @student_user, supervisor_enrolment: @lecturer_enrolment, status: :pending)
    instance = create(:project_instance, project: project, supervisor_enrolment: @lecturer_enrolment, created_by: @student_user, title: '-MinusTitle')
    instance.project_instance_fields.create!(project_template_field: extra_field, value: '@AtValue')

    other_project = create(:project, course: @course, owner: other_student, supervisor_enrolment: @lecturer_enrolment, status: :pending)
    other_instance = create(:project_instance, project: other_project, supervisor_enrolment: @lecturer_enrolment, created_by: other_student, title: "\tTabTitle")
    other_instance.project_instance_fields.create!(project_template_field: extra_field, value: "\rCrValue")

    sign_in @coordinator_user
    get export_csv_course_path(@course)
    assert_response :success

    rows = CSV.parse(response.body)
    headers = rows.first
    assert_includes headers, "'+Header"

    solo_row = rows.find { |r| r[2] == @student_user.email_address }
    assert_equal "'=CMD|calc", solo_row[0]
    assert_equal '12345', solo_row[1]
    assert_equal "'-MinusTitle", solo_row[5]
    assert_equal "'@AtValue", solo_row[7]

    other_row = rows.find { |r| r[2] == other_student.email_address }
    assert_equal 'Alice Smith', other_row[0]
    assert_equal '67890', other_row[1]
    assert_equal "'\tTabTitle", other_row[5]
    assert_equal "'\rCrValue", other_row[7]
  end

  test 'export_csv for grouped course uses name_override and sanitizes group names' do
    grouped_course = create(:course, :grouped)
    create(:enrolment, :coordinator, user: @coordinator_user, course: grouped_course)
    student = create(:user, name: 'Global Member')
    create(:enrolment, user: student, course: grouped_course, name_override: 'Grouped Course Alias')
    group = create(:project_group, course: grouped_course, group_name: '=GroupFormula', confirmed: true)
    create(:project_group_member, user: student, project_group: group)

    sign_in @coordinator_user
    get export_csv_course_path(grouped_course)
    assert_response :success

    rows = CSV.parse(response.body)
    member_row = rows.find { |r| r[2] == student.email_address }
    assert_equal 'Grouped Course Alias', member_row[0]
    assert_equal "'=GroupFormula", member_row[3]
  end

  test 'overview tab renders name_override on my submission, supervised projects, pending and reviewed proposals' do
    @student_user.update!(name: 'Hidden Global Name')
    @student_enrolment.update!(name_override: 'Shown Course Alias')

    approved = create(:project, course: @course, owner: @student_user, supervisor_enrolment: @coordinator_enrolment, status: :approved)
    create(:project_instance, project: approved, supervisor_enrolment: @coordinator_enrolment, created_by: @student_user, status: :approved, title: 'Approved Title')

    student2 = create(:user, name: 'Hidden Global Two')
    create(:enrolment, user: student2, course: @course, name_override: 'Shown Alias Two')
    pending = create(:project, course: @course, owner: student2, supervisor_enrolment: @coordinator_enrolment, status: :pending)
    create(:project_instance, project: pending, supervisor_enrolment: @coordinator_enrolment, created_by: student2, status: :pending, title: 'Pending Title')

    student3 = create(:user, name: 'Hidden Global Three')
    create(:enrolment, user: student3, course: @course, name_override: 'Shown Alias Three')
    rejected = create(:project, course: @course, owner: student3, supervisor_enrolment: @coordinator_enrolment, status: :rejected)
    create(:project_instance, project: rejected, supervisor_enrolment: @coordinator_enrolment, created_by: student3, status: :rejected, title: 'Rejected Title')

    sign_in @coordinator_user
    get course_path(@course)
    assert_response :success
    assert_includes response.body, 'Shown Course Alias'
    assert_includes response.body, 'Shown Alias Two'
    assert_includes response.body, 'Shown Alias Three'
    assert_no_match 'Hidden Global Name', response.body
    assert_no_match 'Hidden Global Two', response.body
    assert_no_match 'Hidden Global Three', response.body

    sign_in @student_user
    get course_path(@course)
    assert_response :success
    assert_select '#my-submission', text: /Shown Course Alias/
    assert_no_match 'Hidden Global Name', response.body
  end

  private

  def build_topic_directory_course
    course = create(:course)
    create(:enrolment, :coordinator, user: @coordinator_user, course: course)
    alice = create(:user, :staff, name: 'Alice Lecturer')
    bob = create(:user, :staff, name: 'Bob Lecturer')
    create(:enrolment, :lecturer, user: alice, course: course)
    create(:enrolment, :lecturer, user: bob, course: course)
    [course, alice, bob]
  end

  def create_topic_on(course, owner, title, status)
    topic = create(:topic, course: course, owner: owner)
    topic.update_column(:status, status)
    create(:topic_instance, topic: topic, created_by: owner, title: title, status: status, version: 1)
    topic
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: 'password' }
  end
end
