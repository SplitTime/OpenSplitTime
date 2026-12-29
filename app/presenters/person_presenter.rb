class PersonPresenter < BasePresenter
  attr_reader :person, :current_user

  delegate :to_param, to: :person

  def initialize(person, view_context)
    @person = person
    @current_user = view_context.current_user
  end

  def efforts
    @efforts ||= EffortPolicy::Scope.new(current_user, person.efforts)
                                    .viewable
                                    .includes(event: :event_group)
                                    .joins(:event)
                                    .finish_info_subquery
                                    .order("events.scheduled_start_time desc")
  end

  # Whether to explain why the user can't claim this person. A hidden name is left out, since the explanation would
  # confirm a guess at it.
  #
  # @return [Boolean]
  def show_claim_help?
    return false if current_user.nil? || current_user.avatar? || person.claimed? || person.obscure_name?

    current_user.shares_name_with?(person) && !current_user.authorized_to_claim?(person)
  end

  def method_missing(method, ...)
    if person.respond_to?(method)
      person.send(method, ...)
    else
      super
    end
  end

  def respond_to_missing?(method, include_private = false)
    person.respond_to?(method, include_private) || super
  end
end
