class StrongConfirmController < ApplicationController
  def show
    dialog = helpers.verified_strong_confirm_dialog(params[:dialog].to_s)
    raise ActiveRecord::RecordNotFound unless dialog && url_from(dialog[:path_on_confirm])

    render "show", locals: dialog
  end
end
