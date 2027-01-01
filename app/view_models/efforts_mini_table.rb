class EffortsMiniTable
  # @param efforts [ActiveRecord::Relation<Effort>] only those the viewer may see
  def initialize(efforts)
    @efforts = efforts
  end

  def effort_rows
    @effort_rows ||= efforts.map { |effort| EffortRow.new(effort) }
  end

  private

  attr_reader :efforts
end
