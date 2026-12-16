module DuplicatePeople
  class Evidence
    # What the evidence needs to know about everyone else in OpenSplitTime: how many person records hold each
    # email and phone the compared people have given, and which of the surnames their emails might contain
    # belong to someone. Each is one query for all the people being compared.
    class PeopleIndex
      EMAIL = Arel::Nodes::NamedFunction.new("LOWER",
                                             [Arel::Nodes::NamedFunction.new("TRIM", [Person.arel_table[:email]])])
      PHONE = Arel::Nodes::NamedFunction.new(
        "RIGHT",
        [
          Arel::Nodes::NamedFunction.new(
            "REGEXP_REPLACE",
            [Person.arel_table[:phone], Arel::Nodes.build_quoted("[^0-9]+"), Arel::Nodes.build_quoted(""),
             Arel::Nodes.build_quoted("g")]
          ),
          Arel::Nodes.build_quoted(10),
        ]
      )
      SURNAME = Arel::Nodes::NamedFunction.new(
        "LOWER",
        [
          Arel::Nodes::NamedFunction.new(
            "REGEXP_REPLACE",
            [Person.arel_table[:last_name], Arel::Nodes.build_quoted("[^a-zA-Z]+"), Arel::Nodes.build_quoted(""),
             Arel::Nodes.build_quoted("g")]
          ),
        ]
      )

      # @param histories [Array<ContactHistory>]
      # @param surname_candidates [Array<String>] letter runs from their emails that might be surnames
      def initialize(histories, surname_candidates)
        @email_counts = counts(EMAIL, histories.flat_map { |history| history.emails.map(&:key) })
        @phone_counts = counts(PHONE, histories.flat_map { |history| history.phones.map(&:key) })
        @surnames = if surname_candidates.empty?
                      Set.new
                    else
                      ::Person.where(SURNAME.in(surname_candidates.uniq))
                              .distinct.pluck(SURNAME).to_set
                    end
      end

      # @return [Integer] how many person records hold this email, as Values.email gives it
      def email_count(email)
        email_counts.fetch(email, 0)
      end

      # @return [Integer] how many person records hold this phone, as its last ten digits
      def phone_count(phone)
        phone_counts.fetch(phone, 0)
      end

      def surname?(name)
        surnames.include?(name)
      end

      private

      attr_reader :email_counts, :phone_counts, :surnames

      def counts(expression, values)
        return {} if values.empty?

        ::Person.where(expression.in(values.uniq)).group(expression).count
      end
    end
  end
end
