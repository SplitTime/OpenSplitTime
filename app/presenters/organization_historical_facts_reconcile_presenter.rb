# An organization's historical facts that need a person, one card for each runner: the facts that share a fact's
# personal details (personal_info_hash), usually one applicant's lottery applications and history. A card stands for
# its group by its first unreconciled fact, and linking that fact links the group.
class OrganizationHistoricalFactsReconcilePresenter < OrganizationPresenter
  include ReconcilingPresenter

  PAGE_SIZE = 20
  HISTORY_SHOWN = 4
  KIND_LABELS = { "dns" => "DNS", "dnf" => "DNF" }.freeze

  attr_reader :after_id

  # @param after_id [Integer, nil] the first fact of the last group of the page before, for the pages after the first
  # @param fact_ids [Array<Integer>, nil] just the groups of these facts, such as one opened from the facts list
  def initialize(organization, view_context, after_id: nil, fact_ids: nil)
    super(organization, view_context)
    @after_id = after_id
    @fact_ids = fact_ids
  end

  # @return [Array<Integer>] runners to link, and runners with placeholder names, who stay unlinked
  def unreconciled_counts
    @unreconciled_counts ||=
      historical_facts.unreconciled.distinct.pluck(:personal_info_hash, :first_name, :last_name).uniq(&:first)
                      .partition { |_hash, first, last| !DuplicatePeople::Evidence::Values.placeholder_name?(first, last) }
                      .map(&:size)
  end

  def anything_unreconciled?
    unreconciled_counts.sum.positive?
  end

  def only_some?
    !fact_ids.nil?
  end

  # The first unreconciled fact of each group of this page, by last name, then id, each after the last of the page
  # before
  def page_records
    @page_records ||= begin
      scope = first_unreconciled_facts.order(:last_name, :id)
      scope = scope.where(personal_info_hash: only_hashes) if only_some?
      scope = scope.where(after_condition) if after_fact
      scope.limit(PAGE_SIZE).to_a
    end
  end

  def next_after_id
    page_records.last.id if page_records.size == PAGE_SIZE
  end

  # @return [Array<HistoricalFact>] every fact of the group, reconciled or not, by year
  def group_facts(fact)
    facts_by_hash.fetch(fact.personal_info_hash, [fact])
  end

  # @return [Array<String>] each email, or phone, the group gives
  def group_values(fact, field)
    group_facts(fact).filter_map { |group_fact| group_fact[field].presence }.uniq
  end

  # @return [String] such as "Lottery application 2025, 2026 · Finished 2019"
  def group_summary(fact)
    group_facts(fact).group_by(&:kind).map do |kind, facts|
      [KIND_LABELS.fetch(kind, kind.humanize), facts.filter_map(&:year).uniq.join(", ")].compact_blank.join(" ")
    end.join(" · ")
  end

  # The candidates of all the group's facts, each person at their best showing
  def ranked_candidates(fact)
    rankings[fact.id] ||= evidence_facts(fact).flat_map { |group_fact| candidates.best(group_fact) }
                                              .group_by { |candidate| candidate.person.id }
                                              .map { |_id, person_candidates| person_candidates.min_by(&:sort_key) }
                                              .sort_by(&:sort_key)
  end

  def same_person_path
    view_context.associate_people_organization_historical_facts_path(organization)
  end

  def same_person_params(fact, person)
    { ids: { fact.id => person.id } }
  end

  def new_person_path
    view_context.create_people_organization_historical_facts_path(organization)
  end

  def new_person_params(fact)
    { fact_ids: [fact.id] }
  end

  # @return [Array<String>] the person's efforts in this organization, such as "Hardrock 2019 finished"
  def candidate_details(person)
    [histories.fetch(person.id, "no #{organization.name} efforts")]
  end

  private

  attr_reader :fact_ids

  delegate :historical_facts, to: :organization, private: true

  def candidate_records
    page_records.reject(&:placeholder_name?).flat_map { |fact| evidence_facts(fact) }
  end

  # The group's unreconciled facts that give a different email or phone; they share everything else the candidates
  # are found by
  def evidence_facts(fact)
    group_facts(fact).select(&:unreconciled?)
                     .uniq { |group_fact| [group_fact.email.to_s.downcase.strip, group_fact.phone.to_s.gsub(/\D/, "")] }
                     .presence || [fact]
  end

  def rankings
    @rankings ||= {}
  end

  def first_unreconciled_facts
    firsts = historical_facts.unreconciled
                             .select("DISTINCT ON (historical_facts.personal_info_hash) historical_facts.*")
                             .reorder(:personal_info_hash, :id)
    HistoricalFact.from(firsts, :historical_facts)
  end

  def only_hashes
    @only_hashes ||= historical_facts.where(id: fact_ids).pluck(:personal_info_hash)
  end

  def facts_by_hash
    @facts_by_hash ||= historical_facts.where(personal_info_hash: page_records.map(&:personal_info_hash))
                                       .ordered_within_person
                                       .group_by(&:personal_info_hash)
  end

  def after_fact
    return @after_fact if defined?(@after_fact)

    @after_fact = after_id && historical_facts.find_by(id: after_id)
  end

  def after_condition
    table = HistoricalFact.arel_table
    table[:last_name].gt(after_fact.last_name)
                     .or(table[:last_name].eq(after_fact.last_name).and(table[:id].gt(after_fact.id)))
  end

  # @return [Hash{Integer => String}] by person id
  def histories
    @histories ||= begin
      person_ids = page_records.reject(&:placeholder_name?)
                               .flat_map { |fact| ranked_candidates(fact).map { |candidate| candidate.person.id } }
                               .uniq
      Effort.joins(event: :event_group)
            .where(person_id: person_ids, event_groups: { organization_id: organization.id })
            .order("events.scheduled_start_time")
            .pluck(:person_id, "event_groups.name", "events.short_name", "events.scheduled_start_time", :started,
                   :finished)
            .group_by(&:first)
            .transform_values { |rows| history_text(rows) }
    end
  end

  def history_text(rows)
    shown = rows.last(HISTORY_SHOWN).map do |_person_id, group_name, short_name, start_time, started, finished|
      name = short_name.present? ? "#{group_name} (#{short_name})" : group_name
      name = "#{name} #{start_time.year}" unless name.include?(start_time.year.to_s)
      "#{name} #{effort_result(start_time, started, finished)}"
    end
    earlier = rows.size - shown.size
    shown.unshift("#{earlier} earlier") if earlier.positive?
    shown.join(", ")
  end

  def effort_result(start_time, started, finished)
    if finished
      "finished"
    elsif started
      "DNF"
    elsif start_time.future?
      "entered"
    else
      "DNS"
    end
  end
end
