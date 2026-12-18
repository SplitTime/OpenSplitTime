module DuplicatePeople
  # A person's, effort's, historical fact's or lottery entry's PaperTrail versions, oldest first, as changes an
  # administrator can read without seeing an email, phone or birthdate: those become DetailTokens, with how the old
  # and new values relate. Names, gender and location are shown as they are, unless the record's name or age is
  # hidden from the user. Any other field that changed is named but not shown, so an emergency contact, a street
  # address or a fact's comments never appear. PaperTrail keeps a record's creation
  # and only its latest changes (PaperTrail.config.version_limit), so older changes in between may be gone.
  class RecordHistory
    SHOWN_FIELDS = {
      "Person" => %w[first_name last_name gender city state_code state_name country_code country_name concealed
                     hide_age obscure_name user_id],
      "Effort" => %w[person_id event_id first_name last_name gender age bib_number city state_code state_name
                     country_code country_name],
      "HistoricalFact" => %w[person_id organization_id kind year quantity first_name last_name gender city state_code
                             state_name country_code country_name],
      "LotteryEntrant" => %w[person_id lottery_division_id first_name last_name gender number_of_tickets withdrawn
                             pre_selected drawn_at service_completed_date city state_code state_name country_code
                             country_name],
    }.freeze
    IGNORED_FIELDS = %w[created_at updated_at slug overall_performance synced_at topic_resource_key].freeze
    NAME_FIELDS = %w[first_name last_name].freeze

    # @param item_type [String] a key of SHOWN_FIELDS
    # @param item_id [Integer]
    # @param tokens [DetailTokens] numbers the emails, phones and birthdates as it meets them
    # @param names_hidden [Boolean] whether the user may see only initials
    # @param age_hidden [Boolean] whether the user may not see ages
    def initialize(item_type, item_id, tokens:, names_hidden: false, age_hidden: false)
      @item_type = item_type
      @tokens = tokens
      @names_hidden = names_hidden
      @age_hidden = age_hidden
      @versions = ::PaperTrail::Version.where(item_type:, item_id:).order(:created_at, :id).to_a
    end

    attr_reader :versions

    # @return [Boolean] whether the record's creation is recorded; PaperTrail never prunes it, so without it the
    #   record predates PaperTrail and its early changes were never recorded
    def creation_recorded?
      versions.any? { |version| version.event == "create" }
    end

    # @return [Boolean] whether PaperTrail may have pruned changes between the creation and the oldest change kept,
    #   as it keeps only the latest version_limit changes
    def may_have_gaps?
      limit = ::PaperTrail.config.version_limit
      limit.is_a?(Numeric) && versions.count { |version| version.event != "create" } >= limit
    end

    # @return [Array<Hash>] oldest first; numbering tokens as it goes
    def entries
      @entries ||= versions.map { |version| entry(version) }
    end

    # Whether the user may see the record's names and ages, by the rules PersonalInfo applies to its own display.
    #
    # @param record [Person, Effort, HistoricalFact, LotteryEntrant]
    # @param user [User]
    # @return [Hash{Symbol => Boolean}] names_hidden and age_hidden
    def self.privacy(record, user)
      source = record.is_a?(::Person) ? record : record.person
      editable = user&.authorized_to_edit?(record)
      return { names_hidden: false, age_hidden: false } if editable || source.nil?

      { names_hidden: source.obscure_name?, age_hidden: source.hide_age? }
    end

    # @param version [PaperTrail::Version]
    # @return [Integer, nil] the user who made the change, or nil for the system or an unknown hand
    def self.user_id(version)
      Integer(version.whodunnit, exception: false)
    end

    private

    attr_reader :item_type, :tokens, :names_hidden, :age_hidden

    def entry(version)
      changes = {}
      other_fields = []
      version.changeset.each do |field, (from, to)|
        next if IGNORED_FIELDS.include?(field)

        if DetailTokens::FIELDS.include?(field.to_sym)
          changes[field] = token_change(field.to_sym, from, to)
        elsif SHOWN_FIELDS.fetch(item_type).include?(field)
          changes[field] = { from: shown(field, from), to: shown(field, to) }
        else
          other_fields << field
        end
      end

      {
        version_id: version.id,
        at: version.created_at,
        event: version.event,
        by_user_id: self.class.user_id(version),
        recorded: version.object_changes.present?,
        changes:,
        other_fields_changed: other_fields,
      }
    end

    def token_change(field, from, to)
      { from: tokens.token(field, from), to: tokens.token(field, to),
        relation: DetailTokens.relation(field, from, to) }
    end

    def shown(field, value)
      return if value.nil?
      return "#{value.to_s.first}." if names_hidden && NAME_FIELDS.include?(field)
      return "hidden" if age_hidden && field == "age"

      value
    end
  end
end
