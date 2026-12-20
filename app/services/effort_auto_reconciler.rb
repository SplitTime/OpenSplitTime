class EffortAutoReconciler
  include ActionView::Helpers::TextHelper

  def self.reconcile(parent, options = {})
    reconciler = new(parent, options)
    reconciler.reconcile
    reconciler.report
  end

  def initialize(parent, options = {})
    @parent = parent
    @background_channel = options[:background_channel]
    efforts = parent.unreconciled_efforts.includes(:event)
    @placeholder_efforts, @unreconciled_efforts = efforts.partition(&:placeholder_name?)
  end

  def reconcile
    assign_response = Interactors::AssignPeopleToEfforts.perform!(matched_hash)
    self.auto_matched_count = assign_response.resources[:saved].size
    create_response = Interactors::CreatePeopleFromEfforts.perform!(not_matched_array)
    self.auto_created_count = create_response.resources[:saved].size
  end

  def report
    [matched_report, created_report, unreconciled_report, placeholder_report].join
  end

  private

  attr_reader :parent, :background_channel, :unreconciled_efforts, :placeholder_efforts
  attr_accessor :auto_matched_count, :auto_created_count

  def candidates
    @candidates ||= DuplicatePeople::ReconcileCandidates.new(unreconciled_efforts)
  end

  def matched_hash
    @matched_hash ||= sure_matches.to_h { |effort, person| [effort.id, person.id] }
  end

  def not_matched_array
    @not_matched_array ||= not_matched_efforts.map(&:id)
  end

  # Linked with no review only to the one candidate the evidence is sure of.
  def sure_matches
    @sure_matches ||= unreconciled_efforts.index_with { |effort| candidates.sure_match(effort) }.compact
  end

  # Given a new person only when nobody could be this runner.
  def not_matched_efforts
    @not_matched_efforts ||= (unreconciled_efforts - sure_matches.keys).reject do |effort|
      candidates.anyone_plausible?(effort)
    end
  end

  def close_matched_count
    unreconciled_efforts.size - sure_matches.size - not_matched_efforts.size
  end

  def matched_report
    if auto_matched_count.positive?
      "We found #{pluralize(auto_matched_count, 'person')} that matched our database. "
    else
      "No people matched our database exactly. "
    end
  end

  def created_report
    if auto_created_count.positive?
      "We created #{pluralize(auto_created_count, 'person')} from efforts that had no close matches. "
    else
      ""
    end
  end

  def unreconciled_report
    if close_matched_count.positive?
      "We found #{pluralize(close_matched_count,
                            'person')} that may or may not match our database. Please reconcile them now. "
    elsif placeholder_efforts.empty?
      "All efforts for #{parent.name} have been reconciled. "
    else
      ""
    end
  end

  def placeholder_report
    return "" if placeholder_efforts.empty?

    "We left #{pluralize(placeholder_efforts.size, 'effort')} with a placeholder name, such as " \
      "\"Anonymous Participant\", unreconciled. Link #{placeholder_efforts.one? ? 'it' : 'them'} to a person only " \
      "if you know who #{placeholder_efforts.one? ? 'it is' : 'they are'}. "
  end
end
