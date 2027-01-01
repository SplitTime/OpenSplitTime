class BestEffortSegmentParameters < BaseParameters
  def self.csv_export_attributes
    %w[
      overall_rank
      gender_rank
      display_first_name
      display_last_name
      gender
      display_age
      display_age_group
      display_age_group_rank
      city
      state_code
      country_code
      course_name
      year
      place
      elapsed_time
      finish_count
    ]
  end

  def self.csv_export_preloads
    [:person]
  end
end
