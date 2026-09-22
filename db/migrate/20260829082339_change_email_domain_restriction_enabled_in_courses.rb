class ChangeEmailDomainRestrictionEnabledInCourses < ActiveRecord::Migration[8.0]
  def change
    Course.find_each do |course|
      course.update_columns(email_domain_restriction_enabled: false)
    end

    change_column_default :courses, :email_domain_restriction_enabled, from: nil, to: false
    change_column_null :courses, :email_domain_restriction_enabled, false
  end
end
