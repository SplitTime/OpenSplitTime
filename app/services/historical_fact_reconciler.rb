class HistoricalFactReconciler
  def self.reconcile(parent, personal_info_hash:, person_id:)
    new(parent, personal_info_hash: personal_info_hash, person_id: person_id).reconcile
  end

  def initialize(parent, personal_info_hash:, person_id:)
    @parent = parent
    @personal_info_hash = personal_info_hash
    @person_id = person_id
  end

  def reconcile
    person = Person.new if person_id == "new"
    person ||= Person.find_by(id: person_id)
    return if person.nil?

    # A new person takes the details of every fact, not only the first, after which it is saved
    created = person.new_record?

    historical_facts.each do |fact|
      ::Interactors::ContributePersonalDetails.perform(fact, person, trusted: created)

      person.historical_facts << fact
      person.save!
    end
  end

  private

  attr_reader :parent, :personal_info_hash, :person_id

  def historical_facts
    parent.historical_facts.where(personal_info_hash: personal_info_hash)
  end
end
