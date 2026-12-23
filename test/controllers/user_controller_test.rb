require 'test_helper'

class UserControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create(:user, name: 'Final Test User')
  end

  test 'profile renders the course-settings-style edit profile chrome' do
    sign_in @user
    get user_profile_path
    assert_response :success
    assert_select 'header' do
      assert_select 'h1', text: 'Edit Profile'
      assert_select 'input[type=submit][value="Save"]'
    end
    assert_select 'h2', text: 'Account Details'
    assert_select 'h2', text: 'Change Password'
    assert_select 'form#edit-profile-form'
    assert_select 'a', text: 'Discard Changes'
    assert_no_match 'Back to Dashboard', response.body
  end

  test 'edit updates the profile and redirects' do
    sign_in @user
    post user_edit_path, params: { user: { name: 'Updated Name', web_link: 'https://example.com', description: 'Hello' } }
    assert_redirected_to user_profile_path
    assert_equal 'Updated Name', @user.reload.name
    assert_equal 'https://example.com', @user.web_link
    assert_equal 'Hello', @user.description
  end

  test 'global profile continues to show users.name unaffected by course name_override' do
    course = create(:course)
    create(:enrolment, user: @user, course: course, name_override: 'Course Alias Only')

    sign_in @user
    get user_profile_path
    assert_response :success
    assert_includes response.body, 'Final Test User'
    assert_no_match 'Course Alias Only', response.body
  end

  test 'handle_claim updates global users.name while preserving course name_override' do
    imported_course = create(:course)
    other_course = create(:course)
    invited = create(:user, name: 'CSV Name', has_registered: false)
    enrolment = create(:enrolment, user: invited, course: imported_course, name_override: 'CSV Name')
    create(:enrolment, user: invited, course: other_course, name_override: nil)
    otp = Otp.create!(user: invited, token: SecureRandom.uuid, verify_only: false)

    post user_handle_claim_path, params: {
      token: otp.token,
      name: 'My Real Name',
      password: 'NewPassword123!',
      password_confirmation: 'NewPassword123!'
    }

    assert_redirected_to '/session/new'
    assert_equal 'My Real Name', invited.reload.name
    assert_equal 'CSV Name', enrolment.reload.name_override
    assert_equal 'CSV Name', invited.display_name_in(imported_course)
    assert_equal 'My Real Name', invited.display_name_in(other_course)
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: 'password' }
  end
end
