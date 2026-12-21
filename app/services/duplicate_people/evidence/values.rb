module DuplicatePeople
  class Evidence
    # Normalizes the emails, phones, birthdates, names and places people give, and recognizes filler.
    module Values
      GMAIL_DOMAINS = %w[gmail.com googlemail.com].freeze
      PLACEHOLDER_EMAIL_LOCAL_PARTS = %w[
        asdf email na no noemail no-email nobody noreply no-reply none null test unknown x xx xxx
      ].freeze
      PLACEHOLDER_EMAIL_DOMAINS = %w[example.com example.net example.org na.com noemail.com none.com test.com].freeze
      SEQUENTIAL_PHONES = %w[0123456789 1234567890 9876543210].freeze
      PLACEHOLDER_NAME_PARTS = %w[anonymous anonymousparticipant anonymousrunner noname tba tbd unknown].freeze
      YOUNGEST_PLAUSIBLE_AGE = 5
      OLDEST_PLAUSIBLE_AGE = 100
      CITY_ABBREVIATIONS = { "ft" => "fort", "mt" => "mount", "st" => "saint" }.freeze

      module_function

      # @return [String, nil] lowercased and trimmed, as the duplicate scan compares emails
      def email(raw)
        raw.to_s.strip.downcase.presence
      end

      # @param email [String] as #email returns it
      # @return [Array(String, String), nil] the local part and domain, with any +tag dropped, and for Gmail
      #   the dots dropped too, or nil when it isn't an email address
      def canonical_email(email)
        local, domain, *rest = email.split("@")
        return if rest.any? || local.blank? || domain.blank? || domain.exclude?(".")

        local = local.split("+").first.to_s
        if GMAIL_DOMAINS.include?(domain)
          local = local.delete(".")
          domain = "gmail.com"
        end
        [local, domain] if local.present?
      end

      def placeholder_email?(email)
        local, domain = canonical_email(email)
        local.nil? || PLACEHOLDER_EMAIL_LOCAL_PARTS.include?(local) || PLACEHOLDER_EMAIL_DOMAINS.include?(domain)
      end

      # @return [String, nil] the digits, or nil when there are none
      def phone_digits(raw)
        raw.to_s.gsub(/\D/, "").presence
      end

      # @param digits [String] as #phone_digits returns it
      # @return [String, nil] the last ten digits, as the duplicate scan compares phones, or nil when there are fewer
      def phone(digits)
        digits.last(10) if digits.length >= 10
      end

      def placeholder_phone?(digits)
        key = phone(digits)
        key.nil? || key[3, 3] == "555" || key.squeeze.length == 1 || SEQUENTIAL_PHONES.include?(key)
      end

      # January 1 is what registrations fill in when they know only the year: in production it is 6.5 times as common
      # as chance among efforts. December 31 appears at chance in every kind of record, so it is a real birthday.
      #
      # @param birthdate [Date]
      # @param event_dates [Array<Date>] the event dates of the person's own efforts
      def placeholder_birthdate?(birthdate, event_dates)
        (birthdate.month == 1 && birthdate.day == 1) ||
          birthdate > Date.current ||
          birthdate.year < 1900 ||
          event_dates.any? { |date| !age_on(date, birthdate).between?(YOUNGEST_PLAUSIBLE_AGE, OLDEST_PLAUSIBLE_AGE) }
      end

      def age_on(date, birthdate)
        date.year - birthdate.year - (date < birthdate.next_year(date.year - birthdate.year) ? 1 : 0)
      end

      # @return [String] lowercase letters only, as the duplicate scan compares names
      def name(raw)
        raw.to_s.downcase.gsub(/[^a-z]/, "")
      end

      # A name that stands in for a runner rather than naming one, as a registration exports someone who asked to stay
      # anonymous: either part is a placeholder word, or neither part has a letter.
      #
      # @return [Boolean]
      def placeholder_name?(first_name, last_name)
        parts = [name(first_name), name(last_name)]
        parts.all?(&:empty?) || parts.intersect?(PLACEHOLDER_NAME_PARTS)
      end

      # A place as far as a record gives it, for comparing places typed freehand: codes upcased, and a city reduced to
      # lowercase letters, with a leading Ft, Mt or St spelled out, so "Ft. Collins" and "Fort Collins" agree.
      #
      # @return [Array(String, String, String), nil] country, state and city, any but not all of which may be nil
      def place(country_code, state_code, city)
        words = city.to_s.downcase.scan(/[a-z]+/)
        words[0] = CITY_ABBREVIATIONS.fetch(words[0], words[0]) if words.any?
        key = [country_code.to_s.strip.upcase.presence, state_code.to_s.strip.upcase.presence, words.join.presence]
        key.any? ? key : nil
      end

      # @return [Array<String>] the runs of letters in an email's local part, split at dots, dashes, digits and the like
      def letter_runs(email)
        email.split("@").first.to_s.split("+").first.to_s.split(/[^a-z]+/).compact_blank
      end
    end
  end
end
