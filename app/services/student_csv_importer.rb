require 'csv'
require 'securerandom'

class StudentCsvImporter
  class ImportError < StandardError; end

  REQUIRED_COLUMNS = ['Last name', 'ID number', 'Email address'].freeze

  def self.call(course:, csv_content:)
    new(course: course, csv_content: csv_content).call
  end

  def initialize(course:, csv_content:)
    @course = course
    @csv_content = csv_content
  end

  def call
    csv_obj = parse_csv
    validate_headers!(csv_obj.headers || [])
    entries = parse_rows(csv_obj)

    pending_emails = []

    ActiveRecord::Base.transaction do
      entries.each do |entry|
        process_entry(entry, pending_emails)
      end
    rescue ActiveRecord::RecordInvalid => e
      raise ImportError, e.record.errors.full_messages.to_sentence
    end

    dispatch_emails(pending_emails)
  end

  private

  def parse_csv
    content = @csv_content.to_s.dup.force_encoding(Encoding::UTF_8)
    raise ImportError, 'CSV parsing failed' unless content.valid_encoding?

    content.delete_prefix!("\uFEFF")
    CSV.parse(content, headers: true, liberal_parsing: true)
  rescue CSV::MalformedCSVError, Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
    raise ImportError, 'CSV parsing failed'
  end

  def validate_headers!(headers)
    REQUIRED_COLUMNS.each do |column|
      raise ImportError, 'CSV file missing required headers' unless headers.include?(column)
    end

    return unless @course.grouped? && !headers.include?('Group')

    raise ImportError, 'Not grouped CSV file'
  end

  def parse_rows(csv_obj)
    entries = []

    csv_obj.each do |row|
      mapped_columns = REQUIRED_COLUMNS.map { |col| row[col] }

      if @course.grouped?
        # Moodle exports an empty group as a row where all student columns are nil.
        next if mapped_columns.all?(&:nil?)

        raise ImportError, 'Invalid CSV file' if mapped_columns.any?(&:nil?) || row['Group'].nil?

        group_name = row['Group'].strip
        raise ImportError, 'Invalid CSV file' if group_name.blank?
      else
        raise ImportError, 'Invalid CSV file' if mapped_columns.any?(&:nil?)

        group_name = nil
      end

      email_address = row['Email address'].strip.downcase
      raise ImportError, 'Invalid CSV file' if email_address.blank?

      entries << {
        name: row['Last name'].strip,
        instid: row['ID number'].strip.delete_prefix('S-'),
        email_address: email_address,
        group_name: group_name
      }
    end

    entries
  end

  def process_entry(entry, pending_emails)
    group = ProjectGroup.find_or_create_by!(group_name: entry[:group_name], course: @course) if @course.grouped?
    user = resolve_user(entry, pending_emails)

    enrolment = Enrolment.find_or_initialize_by(user: user, course: @course, role: :student)
    enrolment.name_override = entry[:name]
    enrolment.save!

    assign_group_member(user, group) if @course.grouped?
  end

  def resolve_user(entry, pending_emails)
    existing_user = User.find_by(email_address: entry[:email_address])

    if existing_user
      raise ImportError, "Cannot enrol #{entry[:email_address]} as a student because they are already staff in this course." if existing_user.enrolments.exists?(course: @course, role: %i[lecturer coordinator])

      existing_user.update!(instid: entry[:instid]) if existing_user.instid.blank? && entry[:instid].present?

      unless existing_user.enrolments.exists?(course: @course)
        pending_emails << {
          type: :course_invite,
          course: @course,
          email_address: existing_user.email_address
        }
      end

      return existing_user
    end

    result = UserCreator.call(
      name: entry[:name],
      email: entry[:email_address],
      password: SecureRandom.base64(24),
      verify_only: false,
      instid: entry[:instid]
    )

    raise ImportError, "Failed to create user #{entry[:email_address]}: #{result.message}" unless result.success?

    pending_emails << {
      type: :propro_invite,
      email_address: result.user.email_address,
      otp_token: result.otp_instance.token
    }

    result.user
  end

  def assign_group_member(user, group)
    group_member = ProjectGroupMember.joins(:project_group)
                                     .find_by(user: user, project_groups: { course_id: @course.id })

    if group_member
      group_member.update!(project_group: group)
    else
      ProjectGroupMember.create!(user: user, project_group: group)
    end
  end

  def dispatch_emails(pending_emails)
    pending_emails.each do |email|
      case email[:type]
      when :propro_invite
        GeneralMailer.with(
          email_address: email[:email_address],
          otp_token: email[:otp_token]
        ).ProPro_Invite.deliver_later
      when :course_invite
        GeneralMailer.with(
          course: email[:course],
          email_address: email[:email_address]
        ).Course_Invite_Notification.deliver_later
      end
    end
  end
end
