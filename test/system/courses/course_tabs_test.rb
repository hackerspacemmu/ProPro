require 'application_system_test_case'

# Tab strip + high-level slate coverage for courses/show. The old To Review tab
# was removed in the Overview refactor (its content moved into the Overview
# tab), the Settings link is now a coordinator-only icon, and the tabs are
# route-per-tab links (ADR 0019) — this file no longer asserts any of those
# old behaviors.
class CourseTabsTest < ApplicationSystemTestCase
  setup do
    @course = create(:course)

    @coordinator_user = create(:user)
    @coordinator_enrolment = create(:enrolment, :coordinator, user: @coordinator_user, course: @course)

    @lecturer_user = create(:user, :staff)
    @lecturer_enrolment = create(:enrolment, :lecturer, user: @lecturer_user, course: @course)

    @student_user = create(:user)
    create(:enrolment, user: @student_user, course: @course)
  end

  test 'coordinator sees the tab set and settings' do
    login_as @coordinator_user
    visit course_path(@course)

    %w[Overview Topics People].each { |tab| assert_text tab }
    assert_no_text 'To Review'
    assert_no_text 'Groups'
    assert_selector 'a[title="Settings"]'
  end

  test 'lecturer sees the tab set without settings' do
    login_as @lecturer_user
    visit course_path(@course)

    %w[Overview Topics People].each { |tab| assert_text tab }
    assert_no_text 'To Review'
    assert_no_text 'Groups'
    assert_no_selector 'a[title="Settings"]'
  end

  test 'student sees the tab set without settings' do
    login_as @student_user
    visit course_path(@course)

    %w[Overview Topics People].each { |tab| assert_text tab }
    assert_no_text 'To Review'
    assert_no_text 'Groups'
    assert_no_selector 'a[title="Settings"]'
    assert_text 'My Submission'
    assert_link 'Create proposal', href: new_course_project_path(@course)
  end

  test 'overview shows pending proposals to the coordinator' do
    pending_project = create(:project, course: @course, supervisor_enrolment: @coordinator_enrolment, status: :pending)
    create(:project_instance, project: pending_project, supervisor_enrolment: @coordinator_enrolment, created_by: @student_user, status: :pending, title: 'Test Proposal')

    login_as @coordinator_user
    visit course_path(@course)

    assert_text 'Pending Proposals'
    assert_text 'Test Proposal'
  end

  test 'overview shows reviewed proposals to the coordinator' do
    redo_project = create(:project, course: @course, supervisor_enrolment: @coordinator_enrolment, status: :redo)
    create(:project_instance, project: redo_project, supervisor_enrolment: @coordinator_enrolment, created_by: @student_user, status: :redo, title: 'Redo Proposal')

    login_as @coordinator_user
    visit course_path(@course)

    assert_text 'Reviewed Proposals'
    assert_text 'Redo Proposal'
  end

  test 'overview supervised projects shows only approved projects' do
    approved = create(:project, course: @course, supervisor_enrolment: @lecturer_enrolment, status: :approved)
    create(:project_instance, project: approved, supervisor_enrolment: @lecturer_enrolment, created_by: @student_user, status: :approved, title: 'Approved Project')

    login_as @lecturer_user
    visit course_path(@course)

    assert_text 'Approved Project'
  end

  test 'settings link uses correct path' do
    login_as @coordinator_user
    visit course_path(@course)

    find('a[title="Settings"]').click
    assert_current_path settings_course_path(@course)
  end

  test 'project details card shows course description' do
    @course.update!(course_description: 'Test course description')
    login_as @student_user
    visit course_path(@course)

    assert_text 'Project Details'
    assert_text 'Test course description'
  end

  test 'overview tab is selected by default' do
    login_as @coordinator_user
    visit course_path(@course)

    assert_selector 'nav[data-testid="content-tabs"] a[aria-current="page"]', text: 'Overview'
  end

  test 'lecturer overview defaults project details collapsed with attachment visible and demotes empty pending sections' do
    @course.update!(course_description: 'Test course description', file_link: 'http://example.test/brief.pdf')
    login_as @lecturer_user
    visit course_path(@course)

    assert_selector '#proposal-guidelines [data-collapsible-sections-section="project-details"][aria-expanded="false"]'
    assert_selector '#proposal-guidelines [data-collapsible-sections-target="body"].hidden', visible: :all
    assert_link 'brief.pdf', href: 'http://example.test/brief.pdf'
    assert_selector '[data-collapsible-sections-storage-key-value]'

    section_ids = all('#pending-proposals, #supervised-projects, #reviewed-proposals').map { |el| el[:id] }
    assert_equal %w[supervised-projects reviewed-proposals pending-proposals], section_ids
    assert_selector '#pending-proposals [data-collapsible-sections-section="pending-proposals"][aria-expanded="false"]'
    assert_selector '#pending-proposals [data-collapsible-sections-target="body"].hidden', visible: :all
    assert_selector '#reviewed-proposals [data-collapsible-sections-section="reviewed-proposals"][aria-expanded="true"]'
  end

  test 'coordinator overview splits pending and reviewed topics and floats non-empty pending sections to the top' do
    pending_project = create(:project, course: @course, supervisor_enrolment: @coordinator_enrolment, status: :pending)
    create(:project_instance, project: pending_project, supervisor_enrolment: @coordinator_enrolment, created_by: @student_user, status: :pending, title: 'Pending Proposal Item')

    redo_topic = create(:topic, course: @course, owner: @lecturer_user, ownership_type: :lecturer, status: :redo)
    create(:topic_instance, topic: redo_topic, created_by: @lecturer_user, status: :redo, title: 'Stale Redo Topic')

    login_as @coordinator_user
    visit course_path(@course)

    section_ids = all('#pending-proposals, #pending-topics, #supervised-projects, #reviewed-proposals, #reviewed-topics').map { |el| el[:id] }
    assert_equal %w[pending-proposals supervised-projects reviewed-proposals reviewed-topics pending-topics], section_ids

    within '#pending-proposals' do
      assert_text 'Pending Proposal Item'
    end
    within '#reviewed-topics' do
      assert_text 'Stale Redo Topic'
    end
    assert_selector '#pending-topics [data-collapsible-sections-section="pending-topics"][aria-expanded="false"]'
  end

  test 'coordinator overview floats pending lecturer topics, puts rejected topics in reviewed, and excludes own topics' do
    pending_topic = create(:topic, course: @course, owner: @lecturer_user, ownership_type: :lecturer, status: :pending)
    create(:topic_instance, topic: pending_topic, created_by: @lecturer_user, status: :pending, title: 'Pending Lecturer Topic')

    rejected_topic = create(:topic, course: @course, owner: @lecturer_user, ownership_type: :lecturer, status: :rejected)
    create(:topic_instance, topic: rejected_topic, created_by: @lecturer_user, status: :rejected, title: 'Rejected Lecturer Topic')

    own_pending_topic = create(:topic, course: @course, owner: @coordinator_user, ownership_type: :lecturer, status: :pending)
    create(:topic_instance, topic: own_pending_topic, created_by: @coordinator_user, status: :pending, title: 'Coordinator Own Pending Topic')

    own_rejected_topic = create(:topic, course: @course, owner: @coordinator_user, ownership_type: :lecturer, status: :rejected)
    create(:topic_instance, topic: own_rejected_topic, created_by: @coordinator_user, status: :rejected, title: 'Coordinator Own Rejected Topic')

    login_as @coordinator_user
    visit course_path(@course)

    section_ids = all('#pending-proposals, #pending-topics, #supervised-projects, #reviewed-proposals, #reviewed-topics').map { |el| el[:id] }
    assert_equal %w[pending-topics supervised-projects reviewed-proposals reviewed-topics pending-proposals], section_ids

    assert_selector '#pending-topics [data-collapsible-sections-section="pending-topics"][aria-expanded="true"]'
    within '#pending-topics' do
      assert_text 'Pending Lecturer Topic'
      assert_no_text 'Coordinator Own Pending Topic'
      assert_no_text 'Rejected Lecturer Topic'
    end

    within '#reviewed-topics' do
      assert_text 'Rejected Lecturer Topic'
      assert_no_text 'Coordinator Own Rejected Topic'
      assert_no_text 'Pending Lecturer Topic'
    end
  end

  test 'coordinator overview hides pending and reviewed topic sections when topics are disabled' do
    @course.update!(toggle_topics: false)
    login_as @coordinator_user
    visit course_path(@course)

    assert_no_selector '#pending-topics'
    assert_no_selector '#reviewed-topics'
  end

  test 'lecturer overview orders pending 2-tier FIFO, supervised A-Z by owner, and reviewed redo before rejected' do
    alice = create(:user, name: 'Alice')
    zara = create(:user, name: 'Zara')

    # Pending: v2 resubmission created earlier should still trail v1 first-round submission
    p_resub = create(:project, course: @course, owner: zara, supervisor_enrolment: @lecturer_enrolment, status: :pending)
    create(:project_instance, project: p_resub, supervisor_enrolment: @lecturer_enrolment, created_by: zara,
                              version: 2, status: :pending, title: 'Resubmitted Proposal', created_at: 3.days.ago)

    p_first = create(:project, course: @course, owner: alice, supervisor_enrolment: @lecturer_enrolment, status: :pending)
    create(:project_instance, project: p_first, supervisor_enrolment: @lecturer_enrolment, created_by: alice,
                              version: 1, status: :pending, title: 'First Round Proposal', created_at: 1.day.ago)

    # Supervised: Alice before Zara
    s_zara = create(:project, course: @course, owner: zara, supervisor_enrolment: @lecturer_enrolment, status: :approved)
    create(:project_instance, project: s_zara, supervisor_enrolment: @lecturer_enrolment, created_by: zara,
                              status: :approved, title: 'Zara Approved Project')

    s_alice = create(:project, course: @course, owner: alice, supervisor_enrolment: @lecturer_enrolment, status: :approved)
    create(:project_instance, project: s_alice, supervisor_enrolment: @lecturer_enrolment, created_by: alice,
                              status: :approved, title: 'Alice Approved Project')

    # Reviewed: redo before rejected even when rejected is newer
    r_rejected = create(:project, course: @course, owner: zara, supervisor_enrolment: @lecturer_enrolment, status: :rejected)
    create(:project_instance, project: r_rejected, supervisor_enrolment: @lecturer_enrolment, created_by: zara,
                              status: :rejected, title: 'Rejected Proposal', updated_at: 5.minutes.ago)

    r_redo = create(:project, course: @course, owner: alice, supervisor_enrolment: @lecturer_enrolment, status: :redo)
    create(:project_instance, project: r_redo, supervisor_enrolment: @lecturer_enrolment, created_by: alice,
                              status: :redo, title: 'Redo Proposal', updated_at: 2.days.ago)

    login_as @lecturer_user
    visit course_path(@course)

    pending_text = find('#pending-proposals').text
    assert_operator pending_text.index('First Round Proposal'), :<, pending_text.index('Resubmitted Proposal')

    supervised_text = find('#supervised-projects').text
    assert_operator supervised_text.index('Alice Approved Project'), :<, supervised_text.index('Zara Approved Project')

    reviewed_text = find('#reviewed-proposals').text
    assert_operator reviewed_text.index('Redo Proposal'), :<, reviewed_text.index('Rejected Proposal')
  end
end
