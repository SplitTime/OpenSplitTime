# A request to link an organization's historical facts to a person, checked before HistoricalFactReconciler does it.
class HistoricalFactMatch
  NEW_PERSON = "new".freeze

  # @param organization [Organization]
  # @param personal_info_hash [String, nil] what the facts to be linked share
  # @param person_id [String, Integer, nil] a person's id, or "new" to create one from the facts
  def initialize(organization, personal_info_hash:, person_id:)
    @organization = organization
    @personal_info_hash = personal_info_hash
    @person_id = person_id
  end

  def valid?
    error_message.nil?
  end

  # @return [String, nil] why the facts can't be linked
  def error_message
    if facts.empty?
      "Those historical facts were not found."
    elsif facts.all?(&:reconciled?)
      "Those historical facts have already been reconciled."
    elsif facts.any?(&:placeholder_name?)
      "Placeholder names are not eligible to link to a Person record."
    elsif person.nil?
      "That person was not found. The record may have been merged or deleted."
    elsif !possible_match?
      "That person is not a possible match for these historical facts."
    end
  end

  # @return [String]
  def person_name
    new_person? ? "new Person" : person.display_full_name
  end

  private

  attr_reader :organization, :personal_info_hash, :person_id

  def new_person?
    person_id == NEW_PERSON
  end

  def person
    @person ||= new_person? ? Person.new : Person.find_by(id: person_id)
  end

  def facts
    return [] if personal_info_hash.blank?

    @facts ||= organization.historical_facts.where(personal_info_hash: personal_info_hash).to_a
  end

  def possible_match?
    return true if new_person?

    candidates = DuplicatePeople::ReconcileCandidates.new(facts)
    facts.any? { |fact| candidates.include?(fact, person.id) }
  end
end
