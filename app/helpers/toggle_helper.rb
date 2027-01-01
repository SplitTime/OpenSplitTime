module ToggleHelper
  def button_to_toggle_check_in(effort)
    if effort.beyond_start?
      button_id = "disabled-effort-#{effort.id}"
      icon_name = "caret-square-right"
      button_text = "Beyond start"
      url = "#"
      params = {}
      disabled = true
      button_class = "primary"
    elsif effort.started?
      button_id = "unstart-effort-#{effort.id}"
      icon_name = "caret-square-right"
      button_text = "Started"
      url = unstart_effort_path(effort)
      params = {}
      disabled = false
      button_class = "primary"
    elsif effort.checked_in?
      button_id = "un-check-in-effort-#{effort.id}"
      icon_name = "check-square"
      button_text = "Checked in"
      url = effort_path(effort)
      params = { effort: { checked_in: false } }
      disabled = false
      button_class = "success"
    else
      button_id = "check-in-effort-#{effort.id}"
      icon_name = "square"
      button_text = "Check in"
      url = effort_path(effort)
      params = { effort: { checked_in: true } }
      disabled = false
      button_class = "outline-secondary"
    end

    html_options = {
      id: button_id,
      class: "btn btn-#{button_class} text-nowrap",
      method: :patch,
      disabled: disabled,
      params: params,
      form_class: "d-grid",
      data: {
        turbo_submits_with: fa_icon("spinner", class: "fa-spin"),
      },
    }

    button_to(url, html_options) { fa_icon(icon_name, text: button_text, type: :regular) }
  end

  # Toggle for marking a runner's crew as having passed through a gating location. Creates a
  # CrewPassage when not yet passed, destroys it when already passed. Carries the frame's current
  # controls so the re-rendered Turbo frame keeps its buffer/sort/filters.
  def button_to_toggle_crew_passage(row:, gating_location_event:, display:, controls:)
    control_params = {
      gating_location_event_id: gating_location_event.id,
      buffer: controls.buffer,
      sort: controls.sort_order,
      hide_departed: controls.hide_departed,
      hide_passed: controls.hide_passed,
      search: controls.search,
    }

    if row.crew_passed?
      url = live_event_group_gating_location_crew_passage_path(display.event_group, display.gating_location,
                                                               row.crew_passage)
      method = :delete
      icon_name = "check-square"
      button_text = "Passed"
      button_class = "success"
      params = control_params
    else
      url = live_event_group_gating_location_crew_passages_path(display.event_group, display.gating_location)
      method = :post
      icon_name = "square"
      button_text = "Mark passed"
      button_class = "outline-secondary"
      params = control_params.merge(effort_id: row.effort_id)
    end

    html_options = {
      class: "btn btn-sm btn-#{button_class} text-nowrap",
      style: "min-width: 9rem;",
      method: method,
      params: params,
      data: { turbo_submits_with: fa_icon("spinner", class: "fa-spin") },
    }

    button_to(url, html_options) { fa_icon(icon_name, text: button_text, type: :regular) }
  end

  def button_to_check_in_all(view_object)
    url = update_all_efforts_event_group_path(view_object.event_group)
    html_options = {
      id: "check_in_all",
      class: "btn btn-success",
      method: "patch",
      params: { efforts: { checked_in: true }, button: :check_in_all },
      data: {
        turbo_confirm: "This will check in all entrants, making them eligible to start. Do you want to proceed?",
        turbo_submits_with: fa_icon("spinner", class: "fa-spin"),
        controller: "tooltip",
        bs_placement: :bottom,
        bs_original_title: "Check in all",
      },
    }
    button_to(url, html_options) { fa_icon("check-square", text: "All", type: :regular) }
  end

  def button_to_check_out_all(view_object)
    url = update_all_efforts_event_group_path(view_object.event_group)
    confirm_message = "This will check out all unstarted entrants, making them ineligible to start. " \
                      "Do you want to proceed?"

    html_options = {
      id: "check_out_all",
      class: "btn btn-outline-secondary",
      method: "patch",
      params: { efforts: { checked_in: false }, button: :check_out_all },
      data: {
        turbo_confirm: confirm_message,
        turbo_submits_with: fa_icon("spinner", class: "fa-spin"),
        controller: "tooltip",
        bs_placement: :bottom,
        bs_original_title: "Check out all",
      },
    }
    button_to(url, html_options) { fa_icon("square", text: "None", type: :regular) }
  end

  def link_to_subscription(subscribable, protocol)
    protocol = protocol.to_s
    raise ArgumentError, "Improper protocol: #{protocol}" unless protocol.in?(%w[email sms])

    update_type = case subscribable.class.name
                  when "Effort"
                    t("subscriptions.toggle.effort_update_type")
                  else
                    raise ArgumentError, "Unknown subscribable class: #{subscribable.class.name}"
                  end

    name = subscribable.name_for_subscribers
    unsubscribe_alert = t("subscriptions.toggle.unsubscribe", update_type: update_type, name: name)

    args = case protocol
           when "email"
             { label: "email",
               icon_name: "envelope",
               subscribe_alert: t("subscriptions.toggle.subscribe_email", update_type: update_type, name: name),
               unsubscribe_alert: unsubscribe_alert }
           when "sms"
             { label: "text",
               icon_name: "message-sms",
               subscribe_alert: t("subscriptions.toggle.subscribe_sms", update_type: update_type, name: name),
               unsubscribe_alert: unsubscribe_alert }
           else
             {}
           end

    return if subscribable.topic_resource_key.blank?

    args.merge!(subscribable: subscribable, protocol: protocol)
    if current_user
      if protocol == "sms" && !current_user.sms_opted_in?
        link_to_sms_opt_in(icon: args[:icon_name], label: args[:label], subscribable: subscribable)
      else
        link_to_toggle_subscription(args)
      end
    else
      button_to_sign_in(icon: args[:icon_name], label: args[:label], subscribable: subscribable, protocol: protocol)
    end
  end

  def link_to_toggle_subscription(args)
    subscribable = args[:subscribable]
    icon_name = args[:icon_name]
    protocol = args[:protocol]
    subscribe_alert = args[:subscribe_alert]
    unsubscribe_alert = args[:unsubscribe_alert]
    label = args[:label]
    existing_subscription = subscribable.subscriptions.find_by(user: current_user, protocol: protocol)

    if existing_subscription&.confirmed?
      url = polymorphic_path([subscribable, existing_subscription])
      button_class = "btn-primary"
      confirm_text = unsubscribe_alert
      method = :delete
    elsif existing_subscription&.pending?
      # Delay long enough for the browser to establish its ActionCable WebSocket
      # subscription before the job's broadcast fires. Without the delay, the
      # broadcasts are pub-subbed before any subscriber is listening, the
      # messages are dropped, and the user has to reload manually.
      RefreshPendingSubscriptionJob.set(wait: 1.second).perform_later(existing_subscription.id)
      url = polymorphic_path([subscribable, existing_subscription])
      button_class = "btn-outline-primary"
      confirm_text = unsubscribe_alert
      method = :delete
      label = "#{label} #{t('subscriptions.toggle.pending_suffix')}"
    else
      url = polymorphic_path([subscribable, :subscriptions], subscription: { protocol: protocol })
      button_class = "btn-outline-secondary"
      confirm_text = subscribe_alert
      method = :post
    end

    html_options = { method: method,
                     class: "#{protocol}-sub btn btn-lg #{button_class}",
                     data: {
                       turbo_confirm: confirm_text,
                       turbo_frame: "_top",
                       turbo_submits_with: fa_icon("spinner", class: "fa-spin", text: protocol),
                     } }
    button_to(url, html_options) { fa_icon(icon_name, text: label, type: :regular) }
  end

  def link_to_sms_opt_in(icon:, label:, subscribable: nil)
    url = if subscribable
            user_settings_sms_messaging_path(
              subscribe_to: subscribable.to_signed_global_id(for: ::UserSettingsController::SUBSCRIBE_GID_PURPOSE).to_s,
            )
          else
            user_settings_sms_messaging_path
          end

    link_to(url, class: "btn btn-lg btn-outline-secondary", data: { turbo_frame: "_top" }) do
      fa_icon(icon, text: label, type: :regular)
    end
  end

  def button_to_sign_in(icon:, label:, subscribable:, protocol:)
    url = new_user_session_path(
      reason: "subscribe",
      subscribe_to: subscribable.to_signed_global_id(for: ::Users::SessionsController::SUBSCRIBE_GID_PURPOSE).to_s,
      notification_protocol: protocol,
    )

    link_to(url, class: "btn btn-lg btn-outline-secondary", data: { turbo_frame: "form_modal" }) do
      fa_icon(icon, text: label, type: :regular)
    end
  end
end
