class UserParameters < BaseParameters
  def self.permitted_query
    permitted + [:id, :confirmed_at, :role, :avatar_first_name, :avatar_last_name]
  end

  def self.permitted
    [
      :first_name,
      :last_name,
      :email,
      :phone,
      :http,
      :https,
      :password,
      :password_confirmation,
      :pref_distance_unit,
      :pref_elevation_unit,
    ]
  end
end
