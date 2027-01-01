module StrongConfirmHelper
  def link_to_strong_confirm(name, path_on_confirm, options)
    dialog = {
      path_on_confirm:,
      message: options[:message],
      required_pattern: options[:required_pattern],
      method: options[:method] || :delete,
      button_text: options[:button_text] || "Permanently Delete",
    }

    link_to name, strong_confirm_path(dialog: strong_confirm_verifier.generate(dialog)),
            class: options[:class],
            disabled: options[:disabled],
            data: { turbo_frame: "form_modal" }.merge(options[:data] || {})
  end

  # @param signed_dialog [String] from a link made by #link_to_strong_confirm
  # @return [Hash, nil] nil unless this app signed it, so that nobody else can choose what the dialog says or does
  def verified_strong_confirm_dialog(signed_dialog)
    strong_confirm_verifier.verified(signed_dialog)&.symbolize_keys
  end

  def link_to_delete_resource(name, path_on_confirm, options)
    resource = options.delete(:resource)
    noteworthy_associations = options.delete(:noteworthy_associations) || []
    additional_warning = options.delete(:additional_warning)
    list_items = to_sentence(noteworthy_associations.map do |e|
      e.to_s.humanize.downcase
    end + ["other related information"])
    resource_name = "#{resource.name&.upcase} #{resource.class.model_name.human.downcase}"
    message = "This will permanently delete the #{resource_name} with all of its #{list_items}."
    message += "\n#{additional_warning}" if additional_warning.present?

    link_to_strong_confirm name, path_on_confirm,
                           options.merge(message: message, required_pattern: resource.name&.upcase)
  end

  private

  def strong_confirm_verifier
    Rails.application.message_verifier(:strong_confirm)
  end
end
