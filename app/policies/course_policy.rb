class CoursePolicy < ApplicationPolicy
  include AuthorizedByOrganization

  class Scope < ApplicationPolicy::Scope
    def post_initialize
    end

    def authorized_to_edit_records
      scope.owned_by(user)
    end

    def authorized_to_view_records
      scope.visible_or_delegated_to(user)
    end
  end

  attr_reader :course

  def post_initialize(course)
    @course = course
  end

  def destroy?
    user.authorized_fully?(course)
  end

  def post_event_course_org?
    user.authorized_to_edit?(course)
  end

  private

  def destination_organization
    course.organization
  end
end
