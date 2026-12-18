module DuplicatePeople
  # A person record's history, for finding where its email, phone and birthdate came from. Tokens are numbered in a
  # fixed order: as the person's versions meet them, oldest first, then the values the record holds now, then those
  # on the person's own efforts, lottery entries, historical facts and claiming account. An effort's history numbered
  # in this person's frame starts from the same numbering, so its tokens mean the same.
  class PersonHistory
    MAX_RELATED = 25
    OWN_SOURCES = [::Effort, ::LotteryEntrant, ::HistoricalFact].freeze
    INCLUDES = { ::Effort => :event, ::HistoricalFact => :organization,
                 ::LotteryEntrant => %i[division lottery] }.freeze

    # @param person [Person]
    # @param user [User]
    def initialize(person, user)
      @person = person
      @tokens = DetailTokens.new(first_name: person.first_name, last_name: person.last_name)
      @record = RecordHistory.new("Person", person.id, tokens:, **RecordHistory.privacy(person, user))
      record.entries
      number_current_values
    end

    attr_reader :tokens

    delegate :entries, :creation_recorded?, :may_have_gaps?, to: :record

    # @return [Hash{Symbol => String, nil}] the token of each value the person record holds now
    def current
      DetailTokens::FIELDS.index_with { |field| tokens.token(field, person[field]) }
    end

    # @return [Hash{String => Hash}] every token's holders
    def described_tokens
      @described_tokens ||= tokens.describe
    end

    # Efforts not linked to this person that hold one of its values, with every move of their person_id that
    # PaperTrail kept: the efforts a copied value most likely came from.
    #
    # @return [Array<Hash>]
    def related_efforts
      related(::Effort, :effort_ids) do |effort|
        { event_name: effort.event&.name, event_date: effort.event&.scheduled_start_time&.to_date }
      end
    end

    # Historical facts not linked to this person that hold one of its values, with their person_id moves: a fact
    # reconciled to this person for a while copies its details onto the record as an effort does.
    #
    # @return [Array<Hash>]
    def related_historical_facts
      related(::HistoricalFact, :historical_fact_ids) do |fact|
        { organization_name: fact.organization&.name, kind: fact.kind, year: fact.year }
      end
    end

    # Lottery entries not linked to this person that hold one of its values, with their person_id moves.
    #
    # @return [Array<Hash>]
    def related_lottery_entrants
      related(::LotteryEntrant, :lottery_entrant_ids) do |entrant|
        { lottery_name: entrant.lottery&.name, division_name: entrant.division&.name }
      end
    end

    # @param model [Class] Effort, HistoricalFact or LotteryEntrant
    # @param ids [Array<Integer>]
    # @return [Hash{Integer => Array<Hash>}] each record's person_id changes, oldest first
    def self.person_moves(model, ids)
      ::PaperTrail::Version.where(item_type: model.name, item_id: ids).order(:created_at, :id).each_with_object(
        Hash.new { |hash, id| hash[id] = [] }
      ) do |version, moves|
        from, to = version.changeset["person_id"]
        next if from == to

        moves[version.item_id] << { version_id: version.id, at: version.created_at, event: version.event,
                                    by_user_id: RecordHistory.user_id(version), from:, to: }
      end
    end

    private

    attr_reader :person, :record

    # Records once linked to this person come first, since they are the likeliest source of a copied value.
    def related(model, ids_key)
      ids = described_tokens.values.flat_map do |token|
        token[:held_by].reject { |holder| holder[:person_id] == person.id }.flat_map { |holder| holder[ids_key] }
      end.uniq.sort
      records = model.where(id: ids).includes(INCLUDES.fetch(model)).index_by(&:id)
      moves = self.class.person_moves(model, ids)

      entries = ids.map do |id|
        record_moves = moves.fetch(id, [])
        {
          id:,
          **(records[id] ? yield(records[id]) : {}),
          person_id: records[id]&.person_id,
          ever_linked_to_this_person: record_moves.any? { |move| [move[:from], move[:to]].include?(person.id) },
          person_moves: record_moves,
        }
      end
      entries.partition { |entry| entry[:ever_linked_to_this_person] }.flatten.first(MAX_RELATED)
    end

    def number_current_values
      DetailTokens::FIELDS.each { |field| tokens.token(field, person[field]) }
      OWN_SOURCES.each do |model|
        model.where(person_id: person.id).order(:id).pluck(*DetailTokens::FIELDS).each do |values|
          DetailTokens::FIELDS.zip(values).each { |field, value| tokens.token(field, value) }
        end
      end
      claimant = person.claimant
      DetailTokens::FIELDS.excluding(:birthdate).each { |field| tokens.token(field, claimant[field]) } if claimant
    end
  end
end
