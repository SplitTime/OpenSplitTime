module Admin
  class DuplicatePersonPairsController < Admin::BaseController
    def index
      authorize DuplicatePersonPair

      pairs = DuplicatePersonPair.pending.ordered
      @presenter = DuplicatePersonPairsPresenter.new(pairs, view_context)

      respond_to do |format|
        format.html
        format.turbo_stream if params[:page].present?
      end
    end

    def dismiss
      pair = DuplicatePersonPair.find(params[:id])
      authorize pair
      pair.dismiss!(current_user)

      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.remove(pair) }
        format.html { redirect_to admin_duplicate_person_pairs_path, notice: "Pair dismissed." }
      end
    end

    def scan
      authorize DuplicatePersonPair
      FindDuplicatePeopleJob.perform_later

      redirect_to admin_duplicate_person_pairs_path,
                  notice: "Scan started. Refresh this page in a few minutes to see the results."
    end
  end
end
