module Results
  class FillEventSeriesTemplate
    # @param event_series [EventSeries]
    # @param events [Array<Event>] the events to score, which may leave out some that the viewer may not see
    def self.perform(event_series, events:)
      new(event_series, events: events).perform
    end

    def initialize(event_series, events:)
      @event_series = event_series
      @events = events
      @series_template = blank_template
    end

    def perform
      compute_series_efforts
      invalid_series_efforts = series_efforts.select(&:invalid?)

      if invalid_series_efforts.present?
        category = ResultsCategory.invalid_category(efforts: invalid_series_efforts)
        series_template.categories = [category]
      else
        Results::Compute.perform(efforts: scored_series_efforts, template: series_template)
      end

      series_template
    end

    private

    attr_reader :event_series, :events, :series_template, :series_efforts

    delegate :results_template, to: :event_series

    def blank_template
      results_template.dup_with_categories
    end

    def scored_series_efforts
      Results::ScoreSeriesEfforts.perform(series_efforts, event_series, events: events)
    end

    def compute_series_efforts
      @series_efforts = ranked_efforts.group_by(&:person_id).map do |person_id, efforts|
        SeriesEffort.new(person: indexed_people[person_id], efforts: efforts, event_series: event_series,
                         events: events)
      end
      @series_efforts.each(&:valid?)
    end

    def indexed_people
      @indexed_people ||= Person.where(id: event_efforts.select(:person_id)).index_by(&:id)
    end

    def ranked_efforts
      @ranked_efforts ||= event_efforts.where(finished: true).finish_info_subquery
    end

    def event_efforts
      Effort.where(event: events)
    end
  end
end
