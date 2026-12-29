module Searchable
  extend ActiveSupport::Concern
  include PgSearch::Model

  included do
    pg_search_scope :search_names_and_locations,
                    against: [:first_name, :last_name, :city, :state_name, :country_name]

    scope :names_locations_default_all, ->(param) { param.present? ? search_names_and_locations(param) : all }
    scope :gender_matches, ->(param) { where("#{table_name}.gender = ?", gender_int(param)) }
    scope :country_matches, ->(param) { where(arel_table["country_code"].matches(country_code_for(param).to_s)) }
    scope :state_matches, ->(param) { where(arel_table["state_code"].matches(state_code_for(param).to_s)) }
    scope :email_matches, ->(param) { where(arel_table["email"].matches(param)) }
    scope :email_matches_or_nil, ->(param) { where(arel_table["email"].matches(param)).or(where(email: nil)) }
    scope :phone_matches, ->(param) { where(arel_table["phone"].matches("%#{param}%")) }
    scope :phone_matches_or_nil, ->(param) { where(arel_table["phone"].matches("%#{param}%")).or(where(phone: nil)) }
    # In these names, % and _ are matched literally, so that a runner entered as "%" doesn't match everyone.
    scope :first_name_matches, lambda { |param|
      where(arel_table["first_name"].matches("%#{sanitize_sql_like(param.to_s)}%"))
    }
    scope :first_name_matches_either_way, lambda { |param|
      first_name_matches(param).or(where("strpos(lower(?), lower(#{table_name}.first_name)) > 0", param.to_s))
    }
    scope :first_name_matches_exact, lambda { |param|
      where(arel_table["first_name"].matches(sanitize_sql_like(param.to_s)))
    }
    scope :last_name_matches, lambda { |param|
      where(arel_table["last_name"].matches("#{sanitize_sql_like(param.to_s)}%"))
    }
    scope :last_name_matches_exact, lambda { |param|
      where(arel_table["last_name"].matches(sanitize_sql_like(param.to_s)))
    }
    scope :full_name_matches, lambda { |param|
      where("regexp_replace((first_name || last_name), '[^a-zA-Z0-9]+', '', 'g') ILIKE ?", normalize(param).to_s)
    }
    # A case-insensitive substring of "first_name last_name", with % and _ matched literally.
    scope :name_contains, lambda { |text|
      full_name = Arel::Nodes::NamedFunction.new(
        "CONCAT_WS", [Arel::Nodes.build_quoted(" "), arel_table[:first_name], arel_table[:last_name]]
      )
      where(full_name.matches("%#{sanitize_sql_like(text)}%"))
    }
  end

  module ClassMethods
    def state_code_for(param)
      param_state = Carmen::Country.coded("US").subregions.named(param) || Carmen::Country.coded("CA").subregions.named(param)
      param_state ? param_state.code : param
    end

    def country_code_for(param)
      param_country = Carmen::Country.named(param)
      param_country ? param_country.code : param
    end

    def gender_int(param)
      gender_params.find { |_, values| values.include?(param) }&.first
    end

    def normalize(param)
      param.gsub(/[\W_]+/, "")
    end

    private

    def union_sql(param, field_name)
      return nil if param.blank?

      klass = name.underscore.pluralize
      terms = param.split
      terms.map { |term| "#{klass}.#{field_name} = '#{term}'" }.join(" OR ")
    end

    def gender_params
      { 0 => ["male", 0, :male],
        1 => ["female", 1, :female] }
    end
  end
end
