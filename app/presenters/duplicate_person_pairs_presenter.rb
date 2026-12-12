class DuplicatePersonPairsPresenter < BasePresenter
  include PagyPresenter

  attr_reader :tier

  def initialize(pairs_scope, view_context)
    @pairs_scope = pairs_scope
    @view_context = view_context
    @params = view_context.prepared_params
    @tier = view_context.params[:tier].presence_in(DuplicatePersonPair.tiers.keys)
  end

  def pairs
    return @pairs if defined?(@pairs)

    @pagy, @pairs = pagy_from_scope(filtered_scope, limit: per_page, page: page)
    @pairs = @pairs.to_a
  end

  def person(id)
    people_by_id[id]
  end

  def pending_counts_by_tier
    @pending_counts_by_tier ||= pairs_scope.reorder(nil).group(:tier).count
  end

  def next_page_url
    view_context.url_for(request.params.merge(page: pagy.next)) if pagy.next
  end

  private

  attr_reader :pairs_scope, :params, :view_context

  delegate :request, to: :view_context, private: true

  def filtered_scope
    tier ? pairs_scope.where(tier: tier) : pairs_scope
  end

  def pagy
    pairs
    @pagy
  end

  def people_by_id
    @people_by_id ||= Person.where(id: pairs.flat_map { |pair| [pair.person_a_id, pair.person_b_id] })
                            .with_age_and_effort_count
                            .index_by(&:id)
  end
end
