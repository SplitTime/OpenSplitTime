class AidStationPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def post_initialize
    end

    def visible_records
      scope.where(event_id: ::Event.visible.select(:id))
    end

    def authorized_to_view_records
      scope.where(event_id: ::Event.visible_or_delegated_to(user).select(:id))
    end
  end

  attr_reader :aid_station

  def post_initialize(aid_station)
    @aid_station = aid_station
  end

  def create?
    user.authorized_fully?(aid_station.event)
  end

  def destroy?
    create?
  end
end
