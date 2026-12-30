module Reconcilable
  extend ActiveSupport::Concern

  def unreconciled_efforts
    efforts.where(person_id: nil)
  end

  # @return [Array<Integer>] the unreconciled efforts to link, and those with placeholder names, which stay unlinked
  def unreconciled_counts
    unreconciled_efforts.pluck(:first_name, :last_name)
                        .partition { |names| !DuplicatePeople::Evidence::Values.placeholder_name?(*names) }
                        .map(&:size)
  end

  def reconciling_left?
    unreconciled_counts.first.positive?
  end
end
