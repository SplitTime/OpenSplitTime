module DuplicatePeople
  # A person record's history, for finding where its email, phone and birthdate came from. Tokens are numbered in a
  # fixed order: as the person's versions meet them, oldest first, then the values the record holds now, then those
  # on the person's own efforts, lottery entries, historical facts and claiming account. An effort's history numbered
  # in this person's frame starts from the same numbering, so its tokens mean the same.
  class PersonHistory
    MAX_RELATED_EFFORTS = 25
    OWN_SOURCES = [::Effort, ::LotteryEntrant, ::HistoricalFact].freeze

    # @param person [Person]
    # @param user [User]
    def initialize(person, user)
      @person = person
      @tokens = DetailTokens.new(last_name: person.last_name)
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
      ids = described_tokens.values.flat_map do |token|
        token[:held_by].reject { |holder| holder[:person_id] == person.id }.flat_map { |holder| holder[:effort_ids] }
      end.uniq.sort.first(MAX_RELATED_EFFORTS)
      efforts = ::Effort.where(id: ids).includes(:event).index_by(&:id)
      moves = self.class.person_moves(ids)

      ids.map do |id|
        effort = efforts[id]
        event = effort&.event
        effort_moves = moves.fetch(id, [])
        {
          id:,
          event_name: event&.name,
          event_date: event&.scheduled_start_time&.to_date,
          person_id: effort&.person_id,
          ever_linked_to_this_person: effort_moves.any? { |move| [move[:from], move[:to]].include?(person.id) },
          person_moves: effort_moves,
        }
      end
    end

    # @param effort_ids [Array<Integer>]
    # @return [Hash{Integer => Array<Hash>}] each effort's person_id changes, oldest first
    def self.person_moves(effort_ids)
      ::PaperTrail::Version.where(item_type: "Effort", item_id: effort_ids).order(:created_at, :id).each_with_object(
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
