class OrganizationHistoricalFactsReconcilePresenter < OrganizationPresenter
  # @param [Organization] organization
  # @param [ActionView::Base] view_context
  def initialize(organization, view_context)
    super
    @selected_fact = find_selected_fact(view_context.params[:historical_fact_id])
  end

  delegate :bio, :email, :flexible_geolocation, :full_name, :display_full_name_non_obscured,
           :phone, :possible_matching_people, to: :master_fact, allow_nil: true

  delegate :id, to: :selected_fact, prefix: true, allow_nil: true

  # @return [ActiveRecord::Relation<HistoricalFact>]
  def relevant_historical_facts
    historical_facts.where(personal_info_hash: selected_fact&.personal_info_hash)
  end

  # @param person [Person]
  # @return [String]
  def match_name(person)
    person.display_full_name_as_match_for(master_fact, current_user)
  end

  # @return [Integer, nil]
  def previous_fact_id
    historical_facts.unreconciled.where("id < ?", lowest_relevant_historical_fact_id).order(id: :desc).pick(:id)
  end

  # @return [Integer, nil]
  def next_fact_id
    historical_facts.unreconciled.where("id > ?", highest_relevant_historical_fact_id).order(id: :asc).pick(:id)
  end

  private

  attr_reader :selected_fact

  delegate :historical_facts, to: :organization, private: true

  # @return [Integer, nil]
  def highest_relevant_historical_fact_id
    relevant_historical_fact_ids.last
  end

  # @return [Integer, nil]
  def lowest_relevant_historical_fact_id
    relevant_historical_fact_ids.first
  end

  # The fact asked for or, without one, the first that needs a person
  #
  # @return [HistoricalFact, nil]
  def find_selected_fact(fact_id)
    fact_id.present? ? historical_facts.find(fact_id) : historical_facts.unreconciled.order(:id).first
  end

  # @return [HistoricalFact, nil]
  def master_fact
    relevant_historical_facts.first
  end

  # @return [Array<Integer>]
  def relevant_historical_fact_ids
    relevant_historical_facts.order(id: :asc).ids
  end
end
