# View object for the courses/show Overview tab.
# Wraps the current user's enrolment and data collections to expose
# intention-revealing methods for section visibility in the view.
class OverviewPresenter
  attr_reader :pending_proposals, :reviewed_proposals, :pending_topics, :reviewed_topics, :submission, :submission_state

  def initialize(enrolment:, approved_projects:, pending_proposals:, reviewed_proposals:, pending_topics:,
                 course_description:, file_link:, submission_state:, submission:, reviewed_topics: [], toggle_topics: true)
    @enrolment = enrolment
    @approved_projects = approved_projects
    @pending_proposals = pending_proposals
    @reviewed_proposals = reviewed_proposals
    @pending_topics = pending_topics
    @reviewed_topics = reviewed_topics
    @course_description = course_description
    @file_link = file_link
    @submission_state = submission_state
    @submission = submission
    @toggle_topics = toggle_topics
  end

  def show_supervised_projects? = !student?
  def show_pending_proposals?    = !student?
  def show_reviewed_proposals?   = !student?
  def show_pending_topics?       = coordinator? && @toggle_topics
  def show_reviewed_topics?      = coordinator? && @toggle_topics

  def supervised_projects = @approved_projects

  # Project Details — three states. Filled when EITHER description or file_link
  # is present (the mockup's "there's nothing here at all" only when BOTH blank).
  # Collapsible (default-collapsed) for lecturers/coordinators so action queues
  # stay near the top; students always see the full brief.
  def project_details_empty?             = @course_description.blank? && @file_link.blank?
  def show_project_details_add_cta?      = coordinator? && project_details_empty?
  def project_details_collapsible?       = !student? && !project_details_empty?
  def project_details_default_collapsed? = project_details_collapsible?

  # My Submission — students only; the state is resolved by the controller.
  def show_my_submission? = student?

  # Non-empty pending queues float above Supervised Projects; empty pending
  # queues sit at the bottom and default to collapsed.
  def ordered_sections
    top = []
    middle = []
    bottom = []

    if show_pending_proposals?
      (@pending_proposals.any? ? top : bottom) << :pending_proposals
    end
    if show_pending_topics?
      (@pending_topics.any? ? top : bottom) << :pending_topics
    end

    middle << :supervised_projects if show_supervised_projects?
    middle << :reviewed_proposals if show_reviewed_proposals?
    middle << :reviewed_topics if show_reviewed_topics?

    top + middle + bottom
  end

  def section_default_collapsed?(section)
    case section
    when :pending_proposals then @pending_proposals.empty?
    when :pending_topics    then @pending_topics.empty?
    else false
    end
  end

  def any_sections?
    (show_supervised_projects? && @approved_projects.any?) ||
      (show_pending_proposals?   && @pending_proposals.any?) ||
      (show_reviewed_proposals?  && @reviewed_proposals.any?) ||
      (show_pending_topics?      && @pending_topics.any?) ||
      (show_reviewed_topics?     && @reviewed_topics.any?)
  end

  private

  def student?     = @enrolment&.student?
  def coordinator? = @enrolment&.coordinator?
end
