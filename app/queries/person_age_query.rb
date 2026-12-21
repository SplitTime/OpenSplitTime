# Finds people by age as Person#current_age_non_obscured gives it: from the birthdate, else from their efforts. A
# hidden age still counts, as it is only compared here, never shown. The bounds are worked out in Ruby, so the
# database only compares.
class PersonAgeQuery
  YEAR_SECONDS = 365.25 * 24 * 60 * 60

  # People within threshold - 1 years of age
  def self.matching(age, threshold = 2)
    return Person.none unless age

    youngest = age - threshold + 1
    oldest = age + threshold - 1
    Person.where(birthdate: birthdates(youngest, oldest))
          .or(Person.where(birthdate: nil).where(efforts_giving_ages(youngest, oldest).arel.exists))
  end

  # The birthdates Person#current_age_from_birthdate makes youngest through oldest today
  def self.birthdates(youngest, oldest)
    now = Time.current
    too_old = now - ((oldest + 1) * 1.year.to_i)
    earliest = too_old.to_date
    earliest += 1 unless earliest.in_time_zone > too_old
    earliest..(now - (youngest * 1.year.to_i)).to_date
  end

  # For the person of the enclosing query, whether their efforts make them youngest through oldest, averaged as
  # Person::SQL[:age_and_effort_count] averages them. Each effort's start less its age estimates a birth time, and
  # the person's age is today less the average of those.
  def self.efforts_giving_ages(youngest, oldest)
    efforts = Effort.arel_table
    today = Time.current.to_date.in_time_zone.to_f / YEAR_SECONDS
    start_years = Arel::Nodes::Division.new(Arel::Nodes::Extract.new(Event.arel_table[:scheduled_start_time], :epoch),
                                            Arel::Nodes.build_quoted(YEAR_SECONDS))
    birth = Arel::Nodes::Avg.new([Arel::Nodes::Subtraction.new(start_years, efforts[:age])])

    Effort.joins(:event).where(efforts[:person_id].eq(Person.arel_table[:id])).group(:person_id)
          .having(birth.gt(today - oldest - 0.5).and(birth.lteq(today - youngest + 0.5)))
          .select(:person_id)
  end
end
