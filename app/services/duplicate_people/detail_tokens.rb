module DuplicatePeople
  # Stands in for the emails, phones and birthdates in a record's history. Each distinct value, keyed as the duplicate
  # evidence keys it, gets a token such as email1, numbered in the order it is first seen, so a token says only that
  # two values are equal. Each token can also say who holds its value now: which person records, and which efforts,
  # lottery entries, historical facts and claiming accounts, grouped by the person they belong to. The values never
  # leave the server.
  class DetailTokens
    FIELDS = %i[email phone birthdate].freeze
    MAX_HOLDERS = 10
    SOURCES = { person: ::Person, effort: ::Effort, lottery_entrant: ::LotteryEntrant,
                historical_fact: ::HistoricalFact, user: ::User }.freeze

    # @param field [Symbol] :email, :phone or :birthdate
    # @return [String, Date, nil] the value as the evidence compares it, or nil when there is none
    def self.key(field, raw)
      return if raw.blank?

      case field
      when :email then Evidence::Values.email(raw)
      when :phone
        digits = Evidence::Values.phone_digits(raw)
        digits && (Evidence::Values.phone(digits) || digits)
      when :birthdate then raw.is_a?(Date) ? raw : Date.parse(raw.to_s)
      end
    rescue Date::Error
      nil
    end

    # @param field [Symbol]
    # @return [String, nil] how two values relate, in the evidence's terms, or nil when either is missing
    def self.relation(field, raw_a, raw_b)
      key_a = key(field, raw_a)
      key_b = key(field, raw_b)
      return unless key_a && key_b

      case field
      when :email then Evidence::EmailComparison.relation(key_a, key_b)
      when :phone then Evidence::PhoneComparison.relation(key_a, key_b)
      when :birthdate then Evidence::BirthdateComparison.relation(key_a, key_b)
      end
    end

    # A birthdate alone is shared by hundreds of people, so only records with this first name or this surname are
    # listed as holding one. The first name finds the person's own records under an earlier surname.
    #
    # @param first_name [String]
    # @param last_name [String]
    def initialize(first_name:, last_name:)
      @first_name = Evidence::Values.name(first_name)
      @last_name = Evidence::Values.name(last_name)
      @keys = FIELDS.index_with { {} }
    end

    # @param field [Symbol]
    # @return [String, nil] the value's token, numbering it if it is new
    def token(field, raw)
      key = self.class.key(field, raw)
      return unless key

      keys.fetch(field)[key] ||= "#{field}#{keys.fetch(field).size + 1}"
    end

    # @param only [Array<String>, nil] the tokens to describe; nil for all of them
    # @return [Hash{String => Hash}] each token's holders, grouped by person, largest first
    def describe(only: nil)
      wanted = keys.transform_values { |tokens| only ? tokens.select { |_, token| only.include?(token) } : tokens }
      holders = FIELDS.index_with { |field| holders_for(field, wanted.fetch(field).keys) }

      wanted.flat_map do |field, tokens|
        tokens.map { |key, token| [token, summarize(holders.fetch(field).fetch(key, []))] }
      end.to_h
    end

    private

    attr_reader :first_name, :last_name, :keys

    Holding = Data.define(:source, :record_id, :person_id)

    def summarize(holdings)
      people = holdings.group_by(&:person_id).map do |person_id, held|
        {
          person_id:,
          on: held.map(&:source).uniq.map(&:to_s),
          effort_ids: record_ids(held, :effort),
          lottery_entrant_ids: record_ids(held, :lottery_entrant),
          historical_fact_ids: record_ids(held, :historical_fact),
        }
      end
      people = people.sort_by { |person| [person[:person_id] ? 0 : 1, person[:person_id].to_i] }
      { holder_count: people.size, held_by: people.first(MAX_HOLDERS) }
    end

    def record_ids(held, source)
      held.select { |holding| holding.source == source }.map(&:record_id).sort
    end

    # @return [Hash{Object => Array<Holding>}] by key
    def holders_for(field, wanted_keys)
      return {} if wanted_keys.empty?

      SOURCES.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(source, model), result|
        next if field == :birthdate && source == :user

        rows(source, model, field, wanted_keys).each do |record_id, person_id, raw, given_name, surname|
          next if field == :birthdate && !namesake?(given_name, surname)

          key = self.class.key(field, raw)
          result[key] << Holding.new(source:, record_id:, person_id:) if wanted_keys.include?(key)
        end
      end
    end

    def rows(source, model, field, wanted_keys)
      scope = model.where(expression(model.arel_table, field).in(wanted_keys.map(&:to_s)))
      case source
      when :person then scope.pluck(:id, :id, field, :first_name, :last_name)
      when :user
        scope.joins(:avatar).pluck(:id, "people.id", "users.#{field}", "people.first_name", "people.last_name")
      else scope.pluck(:id, :person_id, field, :first_name, :last_name)
      end
    end

    def namesake?(given_name, surname)
      Evidence::Values.name(given_name) == first_name || Evidence::Values.name(surname) == last_name
    end

    def expression(table, field)
      case field
      when :email
        Arel::Nodes::NamedFunction.new("LOWER", [Arel::Nodes::NamedFunction.new("TRIM", [table[:email]])])
      when :phone
        digits = Arel::Nodes::NamedFunction.new(
          "REGEXP_REPLACE",
          [table[:phone], Arel::Nodes.build_quoted("[^0-9]+"), Arel::Nodes.build_quoted(""),
           Arel::Nodes.build_quoted("g")]
        )
        Arel::Nodes::NamedFunction.new("RIGHT", [digits, Arel::Nodes.build_quoted(10)])
      when :birthdate then table[:birthdate]
      end
    end
  end
end
