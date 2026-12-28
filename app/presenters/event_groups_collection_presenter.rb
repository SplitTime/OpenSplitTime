# frozen_string_literal: true

class EventGroupsCollectionPresenter < BasePresenter
  include PagyPresenter

  def initialize(view_context)
    @view_context = view_context
  end

  def event_groups
    return @event_groups if defined?(@event_groups)

    @pagy, @event_groups = pagy_from_scope(event_groups_scope, limit: per_page, page: page)
    @event_groups
  end

  def event_groups_count
    @event_groups_count ||= pagy.count
  end

  def show_visibility_columns?
    current_user&.admin? || current_user&.stewardships.present?
  end

  def next_page_url
    view_context.url_for(LinkParams.from(request).merge(page: pagy.next)) if pagy.next
  end

  private

  attr_reader :view_context

  def event_groups_scope
    EventGroupPolicy::Scope.new(current_user, EventGroup)
                           .viewable
                           .search(search_text)
                           .by_group_start_time
                           .preload(:events)
  end

  def pagy
    event_groups
    @pagy
  end

  delegate :current_user, :params, :request, to: :view_context, private: true
end
