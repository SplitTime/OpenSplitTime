module OstMcp
  # Base for the tools that read one effort's, historical fact's or lottery entry's PaperTrail history, even after
  # the record was destroyed, with its emails, phones and birthdates as tokens numbered within the response or in a
  # person's frame.
  class RecordHistoryTool < Tool
    PERSON_ID_PROPERTY = {
      type: "integer", minimum: 1,
      description: "Number tokens as get_person_history numbers this person's. Default: within this response.",
    }.freeze

    class << self
      private

      # @param model [Class] Effort, HistoricalFact or LotteryEntrant
      # @param noun [String] what the record is called in an error
      # @param summary_key [Symbol] the key the record's summary goes under
      # @yieldparam record [ApplicationRecord] the record, or its last state before it was destroyed
      # @yieldreturn [Hash] the record's summary
      def history_response(model, record_id, person_id, user, noun:, summary_key:)
        record = model.find_by(id: record_id) || last_known(model, record_id)
        unless record
          return respond_with_error("There is no #{noun} #{record_id}, and PaperTrail has no record of one.")
        end

        tokens = tokens_for(person_id, record, user)
        return respond_with_error("There is no person #{person_id}.") unless tokens

        history = ::DuplicatePeople::RecordHistory.new(
          model.name, record_id, tokens:, **::DuplicatePeople::RecordHistory.privacy(record, user)
        )
        versions = history.entries
        respond_with(
          summary_key => { id: record_id, exists: record.persisted?, **yield(record),
                           person_id: record.persisted? ? record.person_id : nil },
          has_creation: history.creation_recorded?,
          may_have_gaps: history.may_have_gaps?,
          versions:,
          tokens: tokens.describe(only: used_tokens(versions)),
        )
      end

      # The record as it was before PaperTrail recorded its destruction.
      def last_known(model, record_id)
        ::PaperTrail::Version.where(item_type: model.name, item_id: record_id, event: "destroy")
                             .order(:created_at, :id).last&.reify
      end

      def tokens_for(person_id, record, user)
        unless person_id
          return ::DuplicatePeople::DetailTokens.new(first_name: record.first_name, last_name: record.last_name)
        end

        person = ::Person.find_by(id: person_id)
        person && ::DuplicatePeople::PersonHistory.new(person, user).tokens
      end

      def used_tokens(versions)
        fields = ::DuplicatePeople::DetailTokens::FIELDS.map(&:to_s)
        versions.flat_map do |version|
          version[:changes].slice(*fields).values.flat_map { |change| [change[:from], change[:to]] }
        end.compact.uniq
      end
    end
  end
end
