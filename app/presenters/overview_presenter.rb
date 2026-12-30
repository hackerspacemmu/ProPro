# View object for the courses/show Overview tab.
# Wraps the current user's enrolment and data collections to expose
# intention-revealing methods for section visibility in the view.
class OverviewPresenter
  attr_reader :submission, :submission_state

  def initialize(enrolment:, approved_projects:, pending_proposals:, reviewed_proposals:, pending_topics:,
                 course_description:, file_link:, submission_state:, submission:, reviewed_topics: [],
                 toggle_topics: true, student_name_overrides: {})
    @enrolment = enrolment
    @raw_approved_projects = approved_projects
    @raw_pending_proposals = pending_proposals
    @raw_reviewed_proposals = reviewed_proposals
    @raw_pending_topics = pending_topics
    @raw_reviewed_topics = reviewed_topics
    @course_description = course_description
    @file_link = file_link
    @submission_state = submission_state
    @submission = submission
    @toggle_topics = toggle_topics
    @student_name_overrides = student_name_overrides
  end

  def show_supervised_projects? = !student?
  def show_pending_proposals?    = !student?
  def show_reviewed_proposals?   = !student?
  def show_pending_topics?       = coordinator? && @toggle_topics
  def show_reviewed_topics?      = coordinator? && @toggle_topics

  # 2-tier FIFO: first-round submissions (version 1) before follow-up
  # resubmissions (version 2+), then oldest submission first by instance
  # created_at so in-place typo edits don't lose queue position.
  def pending_proposals
    @pending_proposals ||= @raw_pending_proposals.sort_by do |project|
      latest = latest_project_instance(project)
      [pending_tier(latest), (latest&.created_at || project.created_at).to_f, project.id.to_i]
    end
  end

  def pending_topics
    @pending_topics ||= @raw_pending_topics.sort_by do |topic|
      latest = latest_topic_instance(topic)
      [pending_tier(latest), (latest&.created_at || topic.created_at).to_f, topic.id.to_i]
    end
  end

  # Stable roster order: owner A-Z (respecting course name overrides), then title A-Z.
  def supervised_projects
    @supervised_projects ||= @raw_approved_projects.sort_by do |project|
      latest = latest_project_instance(project)
      [
        project.owner_name(@student_name_overrides).to_s.downcase,
        (latest&.title || project.title).to_s.downcase,
        project.id.to_i
      ]
    end
  end

  # Active follow-ups (redo) before closed-out (rejected), newest first within each.
  def reviewed_proposals
    @reviewed_proposals ||= @raw_reviewed_proposals.sort_by do |project|
      latest = latest_project_instance(project)
      status = (latest&.status || project.status).to_s
      [reviewed_status_rank(status), -(latest&.updated_at || project.updated_at).to_f, -project.id.to_i]
    end
  end

  def reviewed_topics
    @reviewed_topics ||= @raw_reviewed_topics.sort_by do |topic|
      latest = latest_topic_instance(topic)
      status = topic.status.to_s
      [reviewed_status_rank(status), -(latest&.updated_at || topic.updated_at).to_f, -topic.id.to_i]
    end
  end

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
      (@raw_pending_proposals.any? ? top : bottom) << :pending_proposals
    end
    if show_pending_topics?
      (@raw_pending_topics.any? ? top : bottom) << :pending_topics
    end

    middle << :supervised_projects if show_supervised_projects?
    middle << :reviewed_proposals if show_reviewed_proposals?
    middle << :reviewed_topics if show_reviewed_topics?

    top + middle + bottom
  end

  def section_default_collapsed?(section)
    case section
    when :pending_proposals then @raw_pending_proposals.empty?
    when :pending_topics    then @raw_pending_topics.empty?
    else false
    end
  end

  def any_sections?
    (show_supervised_projects? && @raw_approved_projects.any?) ||
      (show_pending_proposals?   && @raw_pending_proposals.any?) ||
      (show_reviewed_proposals?  && @raw_reviewed_proposals.any?) ||
      (show_pending_topics?      && @raw_pending_topics.any?) ||
      (show_reviewed_topics?     && @raw_reviewed_topics.any?)
  end

  private

  def student?     = @enrolment&.student?
  def coordinator? = @enrolment&.coordinator?

  def pending_tier(instance)
    instance.nil? || instance.version.to_i <= 1 ? 0 : 1
  end

  def reviewed_status_rank(status)
    status == 'redo' ? 0 : 1
  end

  def latest_project_instance(project)
    project.project_instances.max_by { |pi| [pi.version.to_i, pi.created_at.to_i, pi.id.to_i] }
  end

  def latest_topic_instance(topic)
    topic.topic_instances.max_by { |ti| [ti.version.to_i, ti.created_at.to_i, ti.id.to_i] }
  end
end
