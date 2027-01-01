module Results
  class SeriesEffort
    include ActiveModel::Validations
    include ActiveModel::Validations::Callbacks

    AGE_DIFFERENCE_THRESHOLD = 2 # years

    attr_reader :person, :efforts
    attr_accessor :points # For duck typing only

    delegate :full_name, :display_full_name, to: :person, allow_nil: true
    delegate :age, :gender, :bio_historic, :flexible_geolocation, :person_id, :template_age, :to_param,
             to: :baseline_effort, allow_nil: true

    validate :verify_effort_consistency
    after_validation :set_template_age

    def initialize(args)
      @person = args[:person]
      @efforts = args[:efforts]
      @event_series = args[:event_series]
      @events = args[:events]
    end

    def complete?
      efforts.map(&:event_id).sort == events.map(&:id).sort
    end

    def event_names
      efforts.map(&:event_name)
    end

    def indexed_points
      indexed_efforts.transform_values(&:points)
    end

    def total_points
      final_points.compact.sum
    end

    def indexed_ranks
      indexed_efforts.transform_values(&:overall_rank)
    end

    def total_rank
      final_ranks.compact.sum
    end

    def indexed_times
      indexed_times_from_start.transform_values { |seconds| TimeConversion.seconds_to_hms(seconds) }
    end

    def total_time
      TimeConversion.seconds_to_hms(total_time_from_start)
    end

    def indexed_times_from_start
      indexed_efforts.transform_values { |effort| effort.final_elapsed_seconds.to_i }
    end

    def total_time_from_start
      final_times_from_start.sum if final_times_from_start.all?(&:present?)
    end

    private

    attr_reader :event_series, :events

    delegate :results_template, to: :event_series

    def final_points
      indexed_points.values
    end

    def final_ranks
      indexed_ranks.values
    end

    def final_times_from_start
      indexed_times_from_start.values
    end

    def indexed_efforts
      @indexed_efforts ||= efforts.index_by(&:event_id)
    end

    def baseline_effort
      @baseline_effort ||= efforts.min_by(&:actual_start_time)
    end

    def verify_effort_consistency
      if efforts.any?(&:unreconciled?)
        efforts.select(&:unreconciled?).each do |effort|
          errors.add(:efforts, :unreconciled, message: "#{effort} must first be reconciled")
        end
        return
      end
      unless efforts.all?(&:age) || age_not_required?
        errors.add(:efforts, :age_and_birthdate_blank, message: "must have an age or birthdate")
      end
      unless efforts.all?(&:actual_start_time)
        errors.add(:efforts, :actual_start_time_blank, message: "must have an actual start time")
      end
      unless efforts.all? { |e| e.person_id == person&.id }
        errors.add(:efforts, :mismatched_with_person, message: "must match the provided person")
      end
      unless efforts.all? { |e| e.gender == person&.gender }
        errors.add(:efforts, :mismatched_genders, message: "must match the provided person's gender")
      end

      return unless efforts.all? { |effort| effort.age && effort.actual_start_time }

      effort_birth_years = efforts.map { |effort| effort.actual_start_time.year - effort.age }.sort
      return unless (effort_birth_years.last - effort_birth_years.first).abs > AGE_DIFFERENCE_THRESHOLD

      errors.add(:efforts, :mismatched_ages,
                 message: "implied birth years based on effort start time and age " \
                          "are too far apart: #{effort_birth_years.to_sentence}")
    end

    def set_template_age
      efforts.each { |effort| effort.template_age = age }
    end

    def age_not_required?
      results_template.categories.all?(&:all_ages?)
    end
  end
end
