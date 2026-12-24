require 'test_helper'
require 'minitest/mock'
require 'ostruct'

class StudentCsvImporterTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @solo_course = create(:course, grouped: false)
    @grouped_course = create(:course, :grouped)
    @other_course = create(:course, grouped: false)
  end

  test 'solo initial import creates users, enrolments with name_override, strips S- prefix, and enqueues invite emails' do
    csv = <<~CSV
      Last name,ID number,Email address
      Ali bin Abu,S-1001,ali@example.com
      Mei Ling,2002,mei@example.com
    CSV

    assert_enqueued_jobs 2, only: ActionMailer::MailDeliveryJob do
      StudentCsvImporter.call(course: @solo_course, csv_content: csv)
    end

    ali = User.find_by!(email_address: 'ali@example.com')
    assert_equal '1001', ali.instid
    assert_equal 'Ali bin Abu', ali.name
    assert_equal 'Ali bin Abu', ali.enrolments.find_by!(course: @solo_course).name_override

    mei = User.find_by!(email_address: 'mei@example.com')
    assert_equal '2002', mei.instid
    assert_equal 'Mei Ling', mei.enrolments.find_by!(course: @solo_course).name_override
  end

  test 'grouped initial import skips empty Moodle group rows and creates groups and memberships' do
    csv = <<~CSV
      Group,Last name,ID number,Email address
      Group A,,,
      Group B,Alice,S-101,alice@example.com
      Group B,Bob,S-102,bob@example.com
    CSV

    assert_enqueued_jobs 2, only: ActionMailer::MailDeliveryJob do
      StudentCsvImporter.call(course: @grouped_course, csv_content: csv)
    end

    assert_nil ProjectGroup.find_by(course: @grouped_course, group_name: 'Group A')
    group_b = ProjectGroup.find_by!(course: @grouped_course, group_name: 'Group B')
    assert_equal 2, group_b.project_group_members.count
    alice = User.find_by!(email_address: 'alice@example.com')
    assert_equal 'Alice', alice.enrolments.find_by!(course: @grouped_course).name_override
  end

  test 're-import updates name_override without modifying users.name or another course override' do
    user = create(:user, name: 'Global Original', email_address: 'student@example.com', instid: '9999')
    other_enr = create(:enrolment, user: user, course: @other_course, name_override: 'Other Course Name')
    enr = create(:enrolment, user: user, course: @solo_course, name_override: 'Initial Alias')

    csv = <<~CSV
      Last name,ID number,Email address
      Updated Alias,S-1234,student@example.com
    CSV

    assert_no_enqueued_jobs only: ActionMailer::MailDeliveryJob do
      StudentCsvImporter.call(course: @solo_course, csv_content: csv)
    end

    assert_equal 'Global Original', user.reload.name
    assert_equal '9999', user.instid
    assert_equal 'Updated Alias', enr.reload.name_override
    assert_equal 'Other Course Name', other_enr.reload.name_override
  end

  test 're-import moving a student to a different group updates membership without duplicates' do
    csv1 = <<~CSV
      Group,Last name,ID number,Email address
      G1,Alice,S-1,alice@example.com
    CSV
    StudentCsvImporter.call(course: @grouped_course, csv_content: csv1)

    csv2 = <<~CSV
      Group,Last name,ID number,Email address
      G2,Alice Updated,S-1,alice@example.com
    CSV
    assert_no_enqueued_jobs only: ActionMailer::MailDeliveryJob do
      StudentCsvImporter.call(course: @grouped_course, csv_content: csv2)
    end

    alice = User.find_by!(email_address: 'alice@example.com')
    memberships = ProjectGroupMember.joins(:project_group).where(user: alice, project_groups: { course_id: @grouped_course.id })
    assert_equal 1, memberships.count
    assert_equal 'G2', memberships.first.project_group.group_name
    assert_equal 'Alice Updated', alice.enrolments.find_by!(course: @grouped_course).name_override
  end

  test 'case-insensitive email matching and duplicate rows do not create duplicates or extra emails' do
    existing = create(:user, name: 'Existing User', email_address: 'alice@example.com')
    csv = <<~CSV
      Last name,ID number,Email address
      Alice First,S-1,ALICE@example.com
      Alice Second,S-1,alice@example.com
      New Student,S-2,NEW@example.com
      New Student Renamed,S-2,new@example.com
    CSV

    assert_enqueued_jobs 2, only: ActionMailer::MailDeliveryJob do
      StudentCsvImporter.call(course: @solo_course, csv_content: csv)
    end

    assert_equal 1, Enrolment.where(user: existing, course: @solo_course, role: :student).count
    assert_equal 'Alice Second', existing.enrolments.find_by!(course: @solo_course).name_override

    new_user = User.find_by!(email_address: 'new@example.com')
    assert_equal 1, Enrolment.where(user: new_user, course: @solo_course, role: :student).count
    assert_equal 'New Student Renamed', new_user.enrolments.find_by!(course: @solo_course).name_override
  end

  test 'blank name_override on re-import normalizes to nil and falls back to user name' do
    user = create(:user, name: 'Real Name', email_address: 'real@example.com')
    enr = create(:enrolment, user: user, course: @solo_course, name_override: 'Old Alias')

    csv = <<~CSV
      Last name,ID number,Email address
         ,S-55,real@example.com
    CSV

    StudentCsvImporter.call(course: @solo_course, csv_content: csv)

    assert_nil enr.reload.name_override
    assert_equal 'Real Name', enr.display_name
  end

  test 'preserves existing non-blank instid and backfills blank instid' do
    with_id = create(:user, email_address: 'hasid@example.com', instid: 'KEEP-99')
    without_id = create(:user, email_address: 'noid@example.com', instid: nil)

    csv = <<~CSV
      Last name,ID number,Email address
      One,S-111,hasid@example.com
      Two,S-222,noid@example.com
    CSV

    StudentCsvImporter.call(course: @solo_course, csv_content: csv)

    assert_equal 'KEEP-99', with_id.reload.instid
    assert_equal '222', without_id.reload.instid
  end

  test 'importing existing course lecturer or coordinator raises ImportError, rolls back, and enqueues zero emails' do
    lecturer = create(:user, :staff, email_address: 'lecturer@example.com')
    create(:enrolment, :lecturer, user: lecturer, course: @grouped_course)

    csv = <<~CSV
      Group,Last name,ID number,Email address
      G1,Valid New Student,S-1,newstudent@example.com
      G1,Staff Person,S-2,lecturer@example.com
    CSV

    assert_no_enqueued_jobs only: ActionMailer::MailDeliveryJob do
      error = assert_raises(StudentCsvImporter::ImportError) do
        StudentCsvImporter.call(course: @grouped_course, csv_content: csv)
      end
      assert_match(/lecturer@example\.com/, error.message)
    end

    assert_nil User.find_by(email_address: 'newstudent@example.com')
    assert_not lecturer.enrolments.exists?(course: @grouped_course, role: :student)
    assert_equal 0, ProjectGroupMember.where(user: lecturer).count

    coordinator = create(:user, :staff, email_address: 'coord@example.com')
    create(:enrolment, :coordinator, user: coordinator, course: @solo_course)
    solo_csv = <<~CSV
      Last name,ID number,Email address
      Coord,S-3,coord@example.com
    CSV

    assert_raises(StudentCsvImporter::ImportError) do
      StudentCsvImporter.call(course: @solo_course, csv_content: solo_csv)
    end
    assert_not coordinator.enrolments.exists?(course: @solo_course, role: :student)
  end

  test 'failing UserCreator raises ImportError, rolls back earlier rows, and enqueues zero emails' do
    existing = create(:user, email_address: 'existing@example.com')
    csv = <<~CSV
      Last name,ID number,Email address
      Existing Student,S-1,existing@example.com
      Failing Student,S-2,fail@example.com
    CSV

    failing_result = OpenStruct.new(success?: false, message: 'boom')

    UserCreator.stub(:call, failing_result) do
      assert_no_enqueued_jobs only: ActionMailer::MailDeliveryJob do
        error = assert_raises(StudentCsvImporter::ImportError) do
          StudentCsvImporter.call(course: @solo_course, csv_content: csv)
        end
        assert_match(/boom/, error.message)
      end
    end

    assert_not existing.enrolments.exists?(course: @solo_course, role: :student)
  end

  test 'raises ImportError for malformed CSV, missing headers, and non-grouped CSV on grouped course' do
    assert_raises(StudentCsvImporter::ImportError) do
      StudentCsvImporter.call(course: @solo_course, csv_content: "\"unclosed quote,a,b\n1,2")
    end

    assert_raises(StudentCsvImporter::ImportError) do
      StudentCsvImporter.call(course: @solo_course, csv_content: "Name,Email\nAlice,a@example.com\n")
    end

    solo_csv = <<~CSV
      Last name,ID number,Email address
      Alice,S-1,alice@example.com
    CSV
    error = assert_raises(StudentCsvImporter::ImportError) do
      StudentCsvImporter.call(course: @grouped_course, csv_content: solo_csv)
    end
    assert_equal 'Not grouped CSV file', error.message
  end

  test 'strips UTF-8 BOM prefix before parsing CSV headers' do
    csv = "\uFEFFLast name,ID number,Email address\nBOM Student,S-777,bom@example.com\n"

    assert_enqueued_jobs 1, only: ActionMailer::MailDeliveryJob do
      StudentCsvImporter.call(course: @solo_course, csv_content: csv)
    end

    user = User.find_by!(email_address: 'bom@example.com')
    assert_equal '777', user.instid
    assert_equal 'BOM Student', user.enrolments.find_by!(course: @solo_course).name_override
  end
end
