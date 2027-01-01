# Testing tool, for development and test only: the runners of the reconcile simulations, each case a runner built to
# land at one level of a reconcile page, alongside the people they could be. A case creates those people and returns
# the runner's details. Every identity is fabricated.
module SimulatedReconcileCases
  CASES = %i[
    sure_email sure_phone sure_birthdate sure_nickname name_change
    likely_email_typo likely_phone_transposed likely_birthdate_swapped
    possible_same_name family_email common_name_one_sure common_name_unknown
    hidden_name_nickname hidden_name_likely
    ruled_out newcomer placeholder
  ].freeze

  NICKNAMES = [%w[Robert Bob male], %w[William Bill male], %w[Michael Mike male], %w[Katherine Kate female],
               %w[Elizabeth Liz female], %w[Jennifer Jen female]].freeze

  YOUNGEST_AGE = 10

  private

  def sure_email
    runner = identity
    create_person(runner.except(:birthdate, :phone), born: runner[:birthdate])
    runner.except(:birthdate, :phone)
  end

  def sure_phone
    runner = identity
    create_person(runner.except(:birthdate, :email), born: runner[:birthdate])
    runner.except(:birthdate, :email)
  end

  def sure_birthdate
    runner = identity
    create_person(runner.except(:email, :phone))
    runner.except(:email, :phone)
  end

  def sure_nickname
    formal, nickname, gender = NICKNAMES.sample
    runner = identity(gender:).merge(first_name: formal)
    create_person(runner.except(:phone))
    runner.except(:birthdate, :phone).merge(first_name: nickname)
  end

  def name_change
    runner = identity(gender: "female")
    create_person(runner.except(:phone).merge(last_name: next_last_name))
    runner.except(:phone)
  end

  def likely_email_typo
    runner = identity
    create_person(runner.except(:birthdate, :phone), born: runner[:birthdate])
    runner.except(:birthdate, :phone).merge(email: one_letter_off(runner[:email]))
  end

  def likely_phone_transposed
    runner = identity
    create_person(runner.except(:birthdate, :email), born: runner[:birthdate])
    runner.except(:birthdate, :email).merge(phone: transposed(runner[:phone]))
  end

  def likely_birthdate_swapped
    runner = identity
    year = runner[:birthdate].year
    month = rand(1..12)
    day = (1..12).to_a.excluding(month).sample
    create_person(runner.except(:email, :phone).merge(birthdate: Date.new(year, month, day)))
    runner.except(:email, :phone).merge(birthdate: Date.new(year, day, month))
  end

  def possible_same_name
    runner = identity
    create_person(runner.slice(:first_name, :last_name, :gender), born: runner[:birthdate])
    runner
  end

  def family_email
    runner = identity(gender: "male")
    relative = identity(gender: "female").merge(last_name: runner[:last_name], email: runner[:email])
    create_person(relative.except(:birthdate, :phone), born: relative[:birthdate])
    runner.except(:birthdate, :phone)
  end

  def common_name_one_sure
    runner = identity
    create_person(runner.except(:email, :phone))
    create_person(runner.except(:email, :phone).merge(birthdate: runner[:birthdate] - rand(8..15).years))
    runner.except(:email, :phone)
  end

  def common_name_unknown
    runner = identity
    create_person(runner.except(:email, :phone))
    create_person(runner.except(:email, :phone).merge(birthdate: runner[:birthdate] - rand(8..15).years))
    runner.slice(:first_name, :last_name, :gender, :state_code, :country_code, :city)
  end

  def hidden_name_nickname
    formal, nickname, gender = NICKNAMES.sample
    runner = identity(gender:).merge(first_name: formal)
    create_person(runner.except(:phone).merge(obscure_name: true))
    runner.except(:birthdate, :phone).merge(first_name: nickname)
  end

  def hidden_name_likely
    runner = identity
    create_person(runner.except(:birthdate, :phone).merge(obscure_name: true), born: runner[:birthdate])
    runner.except(:birthdate, :phone).merge(email: one_letter_off(runner[:email]))
  end

  def ruled_out
    runner = identity
    create_person(runner.except(:email, :phone).merge(birthdate: runner[:birthdate] - rand(8..15).years))
    runner.except(:email, :phone)
  end

  def newcomer
    identity
  end

  def placeholder
    identity.slice(:gender).merge(first_name: "Anonymous", last_name: "Participant")
  end

  def identity(gender: %w[male female].sample)
    first_name = FFaker::Name.send("first_name_#{gender}")
    last_name = next_last_name
    {
      first_name:,
      last_name:,
      gender:,
      birthdate:,
      email: fake_email(first_name, last_name),
      phone: "#{rand(200..999)}#{rand(200..499)}#{format('%04d', rand(10**4))}",
      country_code: "US",
      state_code: Carmen::Country.coded("US").subregions.map(&:code).sample,
      city: FFaker::Address.city,
    }
  end

  def fake_email(first_name, last_name)
    "#{first_name}.#{last_name}#{rand(10..99)}@runners.test".downcase.delete("^a-z0-9.@")
  end

  # Never January 1, which the matching treats as filler, as it does a phone number with a 555 exchange.
  def birthdate
    date = FFaker::Time.between(65.years.ago, 30.years.ago).to_date
    date.yday == 1 ? date.next_day : date
  end

  # Every runner gets a different last name until the list runs out, starting with those nobody in the database has, so
  # that no two people share a full name by chance.
  def next_last_name
    @last_names ||= begin
      taken = Person.distinct.pluck(:last_name).to_set
      FFaker::Name::LAST_NAMES.uniq.shuffle.partition { |name| taken.exclude?(name) }.flatten.cycle
    end
    @last_names.next
  end

  # A person with one to three past efforts in earlier event groups, as a runner with a history has. `born` gives
  # those efforts' ages when the person record has no birthdate. The matching treats a birthdate as filler when it
  # makes someone a small child at one of their efforts, so events before the runner was old enough are left out.
  def create_person(attributes, born: attributes[:birthdate])
    person = Person.create!(attributes)
    events = history_events.select { |event| event.scheduled_start_time > born + YOUNGEST_AGE.years }
    events.sample(rand(1..3)).each do |event|
      age = ((event.scheduled_start_time - born.in_time_zone) / 1.year).to_i
      finished = [true, true, false].sample
      event.efforts.create!(attributes.except(:obscure_name).merge(person:, age:, started: true, finished:))
    end
    person
  end

  # Events over a month old, one for each event group
  def history_events
    @history_events ||= Event.where(scheduled_start_time: ...1.month.ago).order(:scheduled_start_time).to_a
                             .uniq(&:event_group_id)
  end

  def one_letter_off(email)
    local, domain = email.split("@")
    index = rand(local.length)
    index = rand(local.length) until local[index].match?(/[a-z]/)
    local[index] = (("a".."z").to_a - [local[index]]).sample
    "#{local}@#{domain}"
  end

  def transposed(phone)
    digits = phone.chars
    index = (3...(digits.size - 1)).to_a.shuffle.find { |position| digits[position] != digits[position + 1] }
    digits[index], digits[index + 1] = digits[index + 1], digits[index]
    digits.join
  end
end
