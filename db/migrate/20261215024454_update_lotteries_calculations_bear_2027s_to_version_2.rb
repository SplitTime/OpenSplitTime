class UpdateLotteriesCalculationsBear2027sToVersion2 < ActiveRecord::Migration[8.1]
  def change
    update_view :lotteries_calculations_bear_2027s, version: 2, revert_to_version: 1
  end
end
