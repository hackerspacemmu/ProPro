require 'test_helper'

# Plain unit coverage for the Overview tab's presenter-driven states. No browser.
class OverviewPresenterTest < ActiveSupport::TestCase
  setup do
    @course = create(:course)
    @student = create(:user)
    @coordinator = create(:user)
    @student_enrolment = create(:enrolment, :student, user: @student, course: @course)
    @coordinator_enrolment = create(:enrolment, :coordinator, user: @coordinator, course: @course)
  end

  def presenter(enrolment:, description: nil, file_link: nil, submission_state: nil, submission: nil,
                toggle_topics: true, approved_projects: [], pending_proposals: [], reviewed_proposals: [],
                pending_topics: [], reviewed_topics: [], student_name_overrides: {})
    OverviewPresenter.new(
      enrolment: enrolment,
      approved_projects: approved_projects,
      pending_proposals: pending_proposals,
      reviewed_proposals: reviewed_proposals,
      pending_topics: pending_topics,
      reviewed_topics: reviewed_topics,
      course_description: description,
      file_link: file_link,
      submission_state: submission_state,
      submission: submission,
      toggle_topics: toggle_topics,
      student_name_overrides: student_name_overrides
    )
  end

  test 'project_details_empty? is true only when both description and file_link are blank' do
    assert presenter(enrolment: @coordinator_enrolment).project_details_empty?
    assert_not presenter(enrolment: @coordinator_enrolment, description: 'Brief').project_details_empty?
    assert_not presenter(enrolment: @coordinator_enrolment, file_link: 'http://example.test/spec.pdf').project_details_empty?
    assert_not presenter(enrolment: @coordinator_enrolment, description: 'Brief', file_link: 'http://example.test/spec.pdf').project_details_empty?
  end

  test 'show_project_details_add_cta? is coordinator-only and only when empty' do
    assert presenter(enrolment: @coordinator_enrolment).show_project_details_add_cta?
    assert_not presenter(enrolment: @coordinator_enrolment, description: 'Brief').show_project_details_add_cta?
    assert_not presenter(enrolment: @student_enrolment).show_project_details_add_cta?
    assert_not presenter(enrolment: nil).show_project_details_add_cta?
  end

  test 'show_my_submission? is student-only' do
    assert presenter(enrolment: @student_enrolment).show_my_submission?
    assert_not presenter(enrolment: @coordinator_enrolment).show_my_submission?
    assert_not presenter(enrolment: nil).show_my_submission?
  end

  test 'submission_state and submission pass through unchanged' do
    p = presenter(enrolment: @student_enrolment, submission_state: :approved, submission: :dummy_project)
    assert_equal :approved, p.submission_state
    assert_equal :dummy_project, p.submission
  end

  test 'existing section visibility predicates still hold' do
    assert presenter(enrolment: @coordinator_enrolment).show_supervised_projects?
    assert presenter(enrolment: @coordinator_enrolment).show_pending_topics?
    assert_not presenter(enrolment: @student_enrolment).show_supervised_projects?
    assert_not presenter(enrolment: @student_enrolment).show_pending_topics?
  end

  test 'show_pending_topics? is gated on the topics toggle' do
    assert_not presenter(enrolment: @coordinator_enrolment, toggle_topics: false).show_pending_topics?
    assert presenter(enrolment: @coordinator_enrolment, toggle_topics: true).show_pending_topics?
  end

  test 'project_details_collapsible? and default_collapsed? are true only for non-students when filled' do
    lecturer_enrolment = create(:enrolment, :lecturer, user: create(:user, :staff), course: @course)

    assert presenter(enrolment: @coordinator_enrolment, description: 'Brief').project_details_collapsible?
    assert presenter(enrolment: @coordinator_enrolment, description: 'Brief').project_details_default_collapsed?
    assert presenter(enrolment: lecturer_enrolment, file_link: 'http://example.test/spec.pdf').project_details_collapsible?
    assert presenter(enrolment: lecturer_enrolment, file_link: 'http://example.test/spec.pdf').project_details_default_collapsed?

    assert_not presenter(enrolment: @coordinator_enrolment).project_details_collapsible?
    assert_not presenter(enrolment: @coordinator_enrolment).project_details_default_collapsed?
    assert_not presenter(enrolment: @student_enrolment, description: 'Brief').project_details_collapsible?
    assert_not presenter(enrolment: @student_enrolment, description: 'Brief').project_details_default_collapsed?
  end

  test 'ordered_sections floats non-empty pending sections above supervised and demotes empty ones to bottom' do
    all_empty = presenter(enrolment: @coordinator_enrolment)
    assert_equal %i[supervised_projects reviewed_proposals reviewed_topics pending_proposals pending_topics],
                 all_empty.ordered_sections
    assert all_empty.section_default_collapsed?(:pending_proposals)
    assert all_empty.section_default_collapsed?(:pending_topics)
    assert_not all_empty.section_default_collapsed?(:supervised_projects)
    assert_not all_empty.section_default_collapsed?(:reviewed_proposals)
    assert_not all_empty.section_default_collapsed?(:reviewed_topics)

    only_pending_proposals = presenter(enrolment: @coordinator_enrolment, pending_proposals: [:p1])
    assert_equal %i[pending_proposals supervised_projects reviewed_proposals reviewed_topics pending_topics],
                 only_pending_proposals.ordered_sections
    assert_not only_pending_proposals.section_default_collapsed?(:pending_proposals)
    assert only_pending_proposals.section_default_collapsed?(:pending_topics)

    both_pending = presenter(enrolment: @coordinator_enrolment, pending_proposals: [:p1], pending_topics: [:t1])
    assert_equal %i[pending_proposals pending_topics supervised_projects reviewed_proposals reviewed_topics],
                 both_pending.ordered_sections
    assert_not both_pending.section_default_collapsed?(:pending_proposals)
    assert_not both_pending.section_default_collapsed?(:pending_topics)
  end

  test 'show_reviewed_topics? is gated on coordinator role and topics toggle' do
    lecturer_enrolment = create(:enrolment, :lecturer, user: create(:user, :staff), course: @course)

    assert presenter(enrolment: @coordinator_enrolment, toggle_topics: true).show_reviewed_topics?
    assert_not presenter(enrolment: @coordinator_enrolment, toggle_topics: false).show_reviewed_topics?
    assert_not presenter(enrolment: lecturer_enrolment, toggle_topics: true).show_reviewed_topics?
    assert_not presenter(enrolment: @student_enrolment, toggle_topics: true).show_reviewed_topics?
  end

  test 'ordered_sections omits topic sections for lecturers and returns empty for students' do
    lecturer_enrolment = create(:enrolment, :lecturer, user: create(:user, :staff), course: @course)

    assert_equal %i[supervised_projects reviewed_proposals pending_proposals],
                 presenter(enrolment: lecturer_enrolment).ordered_sections
    assert_equal %i[pending_proposals supervised_projects reviewed_proposals],
                 presenter(enrolment: lecturer_enrolment, pending_proposals: [:p1]).ordered_sections
    assert_equal [], presenter(enrolment: @student_enrolment).ordered_sections
  end

  test 'any_sections? accounts for reviewed_topics when topics are enabled' do
    assert presenter(enrolment: @coordinator_enrolment, reviewed_topics: [:t1], toggle_topics: true).any_sections?
    assert_not presenter(enrolment: @coordinator_enrolment, reviewed_topics: [:t1], toggle_topics: false).any_sections?
  end

  test 'pending_proposals sorts 2-tier FIFO: v1 before v2+, oldest created_at first, typo edits keep spot' do
    lecturer_enr = create(:enrolment, :lecturer, user: create(:user, :staff), course: @course)

    v1_old_edited = create(:project, course: @course, owner: @student, supervisor_enrolment: lecturer_enr, status: :pending)
    create(:project_instance, project: v1_old_edited, supervisor_enrolment: lecturer_enr, created_by: @student,
                              version: 1, status: :pending, title: 'V1 Old Edited',
                              created_at: 3.days.ago, updated_at: 5.minutes.ago)

    v1_newer = create(:project, course: @course, owner: create(:user), supervisor_enrolment: lecturer_enr, status: :pending)
    create(:project_instance, project: v1_newer, supervisor_enrolment: lecturer_enr, created_by: @student,
                              version: 1, status: :pending, title: 'V1 Newer',
                              created_at: 1.day.ago, updated_at: 1.day.ago)

    v3_older_resub = create(:project, course: @course, owner: create(:user), supervisor_enrolment: lecturer_enr, status: :pending)
    create(:project_instance, project: v3_older_resub, supervisor_enrolment: lecturer_enr, created_by: @student,
                              version: 3, status: :pending, title: 'V3 Older Resub',
                              created_at: 4.days.ago, updated_at: 4.days.ago)

    v2_newer_resub = create(:project, course: @course, owner: create(:user), supervisor_enrolment: lecturer_enr, status: :pending)
    create(:project_instance, project: v2_newer_resub, supervisor_enrolment: lecturer_enr, created_by: @student,
                              version: 2, status: :pending, title: 'V2 Newer Resub',
                              created_at: 2.days.ago, updated_at: 2.days.ago)

    p = presenter(enrolment: lecturer_enr, pending_proposals: [v2_newer_resub, v1_newer, v3_older_resub, v1_old_edited])
    assert_equal [v1_old_edited, v1_newer, v3_older_resub, v2_newer_resub], p.pending_proposals
  end

  test 'pending_topics sorts 2-tier FIFO: v1 before v2+, oldest created_at first' do
    lecturer = create(:user, :staff)

    v1_old = create(:topic, course: @course, owner: lecturer, ownership_type: :lecturer, status: :pending)
    create(:topic_instance, topic: v1_old, created_by: lecturer, version: 1, status: :pending, title: 'Topic V1 Old',
                            created_at: 3.days.ago, updated_at: 1.minute.ago)

    v1_new = create(:topic, course: @course, owner: lecturer, ownership_type: :lecturer, status: :pending)
    create(:topic_instance, topic: v1_new, created_by: lecturer, version: 1, status: :pending, title: 'Topic V1 New',
                            created_at: 1.day.ago, updated_at: 1.day.ago)

    v2_old = create(:topic, course: @course, owner: lecturer, ownership_type: :lecturer, status: :pending)
    create(:topic_instance, topic: v2_old, created_by: lecturer, version: 2, status: :pending, title: 'Topic V2 Old',
                            created_at: 5.days.ago, updated_at: 5.days.ago)

    p = presenter(enrolment: @coordinator_enrolment, pending_topics: [v2_old, v1_new, v1_old])
    assert_equal [v1_old, v1_new, v2_old], p.pending_topics
  end

  test 'supervised_projects sorts A-Z by owner name respecting overrides, then title' do
    lecturer_enr = create(:enrolment, :lecturer, user: create(:user, :staff), course: @course)
    zara = create(:user, name: 'Zara')
    alice = create(:user, name: 'alice')
    bob = create(:user, name: 'Bob')

    p_zara = create(:project, course: @course, owner: zara, supervisor_enrolment: lecturer_enr, status: :approved)
    create(:project_instance, project: p_zara, supervisor_enrolment: lecturer_enr, created_by: zara, status: :approved, title: 'Zeta')

    p_alice_b = create(:project, course: @course, owner: alice, supervisor_enrolment: lecturer_enr, status: :approved)
    create(:project_instance, project: p_alice_b, supervisor_enrolment: lecturer_enr, created_by: alice, status: :approved, title: 'Beta')

    p_alice_a = create(:project, course: @course, owner: alice, supervisor_enrolment: lecturer_enr, status: :approved)
    create(:project_instance, project: p_alice_a, supervisor_enrolment: lecturer_enr, created_by: alice, status: :approved, title: 'Alpha')

    p_bob = create(:project, course: @course, owner: bob, supervisor_enrolment: lecturer_enr, status: :approved)
    create(:project_instance, project: p_bob, supervisor_enrolment: lecturer_enr, created_by: bob, status: :approved, title: 'Gamma')

    # Override Zara to "Aaron" so she sorts first; Alice's projects tie-break by title A-Z
    p = presenter(
      enrolment: lecturer_enr,
      approved_projects: [p_bob, p_alice_b, p_zara, p_alice_a],
      student_name_overrides: { zara.id => 'Aaron' }
    )
    assert_equal [p_zara, p_alice_a, p_alice_b, p_bob], p.supervised_projects
  end

  test 'reviewed_proposals and reviewed_topics sort redo before rejected, newest updated_at first' do
    lecturer = create(:user, :staff)
    lecturer_enr = create(:enrolment, :lecturer, user: lecturer, course: @course)

    redo_old = create(:project, course: @course, owner: @student, supervisor_enrolment: lecturer_enr, status: :redo)
    create(:project_instance, project: redo_old, supervisor_enrolment: lecturer_enr, created_by: @student,
                              status: :redo, title: 'Redo Old', updated_at: 3.days.ago)

    redo_new = create(:project, course: @course, owner: create(:user), supervisor_enrolment: lecturer_enr, status: :redo)
    create(:project_instance, project: redo_new, supervisor_enrolment: lecturer_enr, created_by: @student,
                              status: :redo, title: 'Redo New', updated_at: 1.hour.ago)

    rejected_new = create(:project, course: @course, owner: create(:user), supervisor_enrolment: lecturer_enr, status: :rejected)
    create(:project_instance, project: rejected_new, supervisor_enrolment: lecturer_enr, created_by: @student,
                              status: :rejected, title: 'Rejected New', updated_at: 5.minutes.ago)

    rejected_old = create(:project, course: @course, owner: create(:user), supervisor_enrolment: lecturer_enr, status: :rejected)
    create(:project_instance, project: rejected_old, supervisor_enrolment: lecturer_enr, created_by: @student,
                              status: :rejected, title: 'Rejected Old', updated_at: 2.days.ago)

    t_redo_old = create(:topic, course: @course, owner: lecturer, ownership_type: :lecturer, status: :redo)
    create(:topic_instance, topic: t_redo_old, created_by: lecturer, status: :redo, title: 'T Redo Old', updated_at: 2.days.ago)

    t_redo_new = create(:topic, course: @course, owner: lecturer, ownership_type: :lecturer, status: :redo)
    create(:topic_instance, topic: t_redo_new, created_by: lecturer, status: :redo, title: 'T Redo New', updated_at: 1.hour.ago)

    t_rej_new = create(:topic, course: @course, owner: lecturer, ownership_type: :lecturer, status: :rejected)
    create(:topic_instance, topic: t_rej_new, created_by: lecturer, status: :rejected, title: 'T Rej New', updated_at: 5.minutes.ago)

    p = presenter(
      enrolment: @coordinator_enrolment,
      reviewed_proposals: [rejected_old, redo_old, rejected_new, redo_new],
      reviewed_topics: [t_rej_new, t_redo_old, t_redo_new]
    )
    assert_equal [redo_new, redo_old, rejected_new, rejected_old], p.reviewed_proposals
    assert_equal [t_redo_new, t_redo_old, t_rej_new], p.reviewed_topics
  end
end
