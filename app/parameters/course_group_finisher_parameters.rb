class CourseGroupFinisherParameters < BaseParameters
  def self.csv_export_attributes
    %w[
      display_first_name
      display_last_name
      gender
      city
      state_code
      country_code
      finish_count
    ]
  end

  def self.csv_export_preloads
    [:person]
  end

  def self.permitted_query
    %w[
      filter
      gender
      search

      country_code
      finish_count
      first_name
      last_name
      state_code
    ]
  end
end
