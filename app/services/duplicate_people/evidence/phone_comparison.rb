module DuplicatePeople
  class Evidence
    # Compares two people's phones by their last ten digits.
    class PhoneComparison < ContactComparison
      RELATIONS = %w[same digits_transposed one_digit_off same_last_seven different].freeze
      SAME_RELATIONS = %w[same].freeze

      private

      def values(history)
        history.phones
      end

      def placeholder?(phone)
        Values.placeholder_phone?(phone)
      end

      def count(phone)
        index.phone_count(phone)
      end

      def relation(phone_a, phone_b)
        return "same" if phone_a == phone_b
        return "digits_transposed" if EditDistance.transposed?(phone_a, phone_b)
        return "one_digit_off" if EditDistance.one_character_off?(phone_a, phone_b)
        return "same_last_seven" if phone_a.last(7) == phone_b.last(7)

        "different"
      end
    end
  end
end
