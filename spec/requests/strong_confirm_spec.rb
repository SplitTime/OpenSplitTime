require "rails_helper"

RSpec.describe "Strong confirm dialog" do
  include Warden::Test::Helpers

  let(:organization) { organizations(:hardrock) }
  let(:verifier) { Rails.application.message_verifier(:strong_confirm) }
  let(:dialog) do
    { path_on_confirm: organization_path(organization), message: "Delete it?", required_pattern: "YES",
      method: "delete", button_text: "Delete" }
  end
  let(:form) { response.parsed_body.at_css("#form_modal form") }

  before { login_as users(:admin_user), scope: :user }

  after { Warden.test_reset! }

  it "opens from a delete link in the app" do
    get edit_organization_path(organization)
    get response.parsed_body.at_css("a[href^='/strong_confirm']")["href"]

    expect(response).to have_http_status(:ok)
    expect(form["action"]).to eq("/organizations/hardrock")
    expect(form.at_css("input[name=_method]")["value"]).to eq("delete")
    expect(form.at_css("button").text).to eq("Permanently Delete")
    expect(response.parsed_body.at_css("#form_modal").text)
      .to include("This will permanently delete the HARDROCK organization", "please type HARDROCK below")
  end

  it "opens from a link with its own method and button text" do
    lottery = lotteries(:lottery_with_tickets_and_draws)
    get draw_tickets_organization_lottery_path(lottery.organization, lottery)
    link = response.parsed_body.css("a[href^='/strong_confirm']").find { |a| a.text == "Draw All Tickets" }
    get link["href"]

    expect(form["action"]).to start_with("/organizations/#{lottery.organization.slug}/lotteries/#{lottery.slug}/draw_all")
    expect(form["method"]).to eq("post")
    expect(form.at_css("input[name=_method]")).to be_nil
    expect(form.at_css("button").text).to eq("Draw All Tickets")
  end

  it "is not found when the link gives the details unsigned" do
    unsigned = { on_confirm: "/users/third-user?user[role]=admin", method: "patch", message: "Hello",
                 required_pattern: "YES", button_text: "Continue" }

    expect { get strong_confirm_path(unsigned) }.to raise_error(ActiveRecord::RecordNotFound)
    expect { get strong_confirm_path(dialog: dialog) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "is not found when the signed details were altered" do
    _, signature = verifier.generate(dialog).split("--")
    altered = Base64.strict_encode64(dialog.merge(path_on_confirm: "/users/third-user").to_json)

    expect { get strong_confirm_path(dialog: "#{altered}--#{signature}") }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "is not found when the details were signed for something else" do
    signed = Rails.application.message_verifier(:something_else).generate(dialog)

    expect { get strong_confirm_path(dialog: signed) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  ["javascript:alert(1)", "https://other.example/users", "//other.example/users"].each do |target|
    it "is not found when the target is #{target}, even signed" do
      signed = verifier.generate(dialog.merge(path_on_confirm: target))

      expect { get strong_confirm_path(dialog: signed) }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end
end
