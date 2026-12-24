require 'test_helper'

# people#show — one student's participant profile (ADR 0022 phase 1). The
# behavior that matters here is scoping/authorization; the presentation is the
# old courses#profile student branch, moved verbatim.
class PeopleControllerTest < ActionDispatch::IntegrationTest
  setup do
    @course = create(:course)
    @coordinator = create(:user)
    create(:enrolment, :coordinator, user: @coordinator, course: @course)

    @student = create(:user)
    create(:enrolment, user: @student, course: @course)
  end

  test 'renders for a coordinator' do
    sign_in @coordinator
    get course_person_path(@course, @student)
    assert_response :success
    assert_select 'h1#student-name', text: @student.name
  end

  test 'a student from another course 404s' do
    outsider = create(:user)
    create(:enrolment, user: outsider, course: create(:course))

    sign_in @coordinator
    get course_person_path(@course, outsider)
    assert_response :not_found
  end

  test 'an invited (unregistered) student resolves' do
    invited = create(:user, has_registered: false)
    create(:enrolment, user: invited, course: @course)

    sign_in @coordinator
    get course_person_path(@course, invited)
    assert_response :success
    assert_select 'h1#student-name', text: invited.name
  end

  test 'Remove From Course renders only for a coordinator' do
    sign_in @coordinator
    get course_person_path(@course, @student)
    assert_match 'Remove From Course', response.body

    sign_in @student
    get course_person_path(@course, @student)
    assert_no_match 'Remove From Course', response.body
  end

  test 'people index full-page and HTMX render, search, and sort by name_override' do
    @student.update!(name: 'Zed Global')
    @course.enrolments.find_by!(user: @student).update!(name_override: 'Alpha Override')

    second = create(:user, name: 'Aaron Global')
    create(:enrolment, user: second, course: @course, name_override: 'Zulu Override')

    sign_in @coordinator
    get course_people_path(@course)
    assert_response :success
    assert_includes response.body, 'Alpha Override'
    assert_no_match 'Zed Global', response.body
    assert response.body.index('Alpha Override') < response.body.index('Zulu Override')

    # HTMX search matches override
    get course_people_path(@course), headers: { 'HTTP_HX_REQUEST' => 'true' }, params: { search_query: 'Alpha Override' }
    assert_response :success
    assert_includes response.body, 'Alpha Override'
    assert_no_match 'Zulu Override', response.body

    # HTMX search does NOT falsely match overridden global name
    get course_people_path(@course), headers: { 'HTTP_HX_REQUEST' => 'true' }, params: { search_query: 'Zed Global' }
    assert_response :success
    assert_includes response.body, 'No students match your current filters.'
    assert_no_match 'Alpha Override', response.body

    # HTMX desc sort follows override
    get course_people_path(@course), headers: { 'HTTP_HX_REQUEST' => 'true' }, params: { sort_by: 'student_name', sort_dir: 'desc' }
    assert_response :success
    assert response.body.index('Zulu Override') < response.body.index('Alpha Override')
  end

  test 'people show displays name_override and isolates overrides across courses' do
    @student.update!(name: 'Global Real Name')
    @course.enrolments.find_by!(user: @student).update!(name_override: 'Course A Alias')

    course_b = create(:course)
    create(:enrolment, :coordinator, user: @coordinator, course: course_b)
    create(:enrolment, user: @student, course: course_b, name_override: nil)

    sign_in @coordinator
    get course_person_path(@course, @student)
    assert_response :success
    assert_select 'h1#student-name', text: 'Course A Alias'
    assert_select 'title', text: /Course A Alias/

    get course_person_path(course_b, @student)
    assert_response :success
    assert_select 'h1#student-name', text: 'Global Real Name'

    get course_people_path(course_b)
    assert_response :success
    assert_includes response.body, 'Global Real Name'
    assert_no_match 'Course A Alias', response.body
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: 'password' }
  end
end
