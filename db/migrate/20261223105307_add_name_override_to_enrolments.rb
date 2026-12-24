class AddNameOverrideToEnrolments < ActiveRecord::Migration[8.0]
  def change
    add_column :enrolments, :name_override, :string
  end
end
