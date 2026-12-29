class PersonParameters < BaseParameters
  def self.permitted
    [:id, :slug, :city, :state_code, :country_code, :first_name, :last_name, :gender, :email, :phone, :birthdate,
     :hide_age, :obscure_name, :photo]
  end

  # Any user can filter and sort people by these, so private fields are left out.
  def self.permitted_query
    permitted - [:birthdate, :email, :phone] + [:current_age_from_efforts]
  end
end
