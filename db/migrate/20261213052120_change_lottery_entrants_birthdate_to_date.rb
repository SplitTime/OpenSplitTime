class ChangeLotteryEntrantsBirthdateToDate < ActiveRecord::Migration[8.1]
  def up
    change_column :lottery_entrants, :birthdate, :date, using: "nullif(birthdate, '')::date"
  end

  def down
    change_column :lottery_entrants, :birthdate, :string, using: "birthdate::text"
  end
end
