class SplitTimePolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def post_initialize
    end

    def authorized_to_edit_records
      scope.delegated_to(user)
    end

    def authorized_to_view_records
      scope.visible_or_delegated_to(user)
    end
  end

  attr_reader :split_time

  def post_initialize(split_time)
    @split_time = split_time
  end

  # SplitTime will almost always be created via event effort import, live entry, or effort update split times.
  # Requiring admin authority to create a split_time via Api::V1::SplitTimesController#create avoids the possibility
  # for vandalism by the creation of confusing data.

  def create?
    user.admin?
  end

  def update?
    user.admin? || (split_time.effort.present? && user.authorized_to_edit?(split_time.effort))
  end

  def destroy?
    update?
  end

  def import?
    user.present?
  end
end
