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
                toggle_topics: true, pending_proposals: [], pending_topics: [], reviewed_topics: [])
    OverviewPresenter.new(
      enrolment: enrolment,
      approved_projects: [],
      pending_proposals: pending_proposals,
      reviewed_proposals: [],
      pending_topics: pending_topics,
      reviewed_topics: reviewed_topics,
      course_description: description,
      file_link: file_link,
      submission_state: submission_state,
      submission: submission,
      toggle_topics: toggle_topics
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
end
