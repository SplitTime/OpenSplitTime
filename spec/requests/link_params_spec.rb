require "rails_helper"

RSpec.describe "Links back to the current page" do
  let(:url_options) { { host: "other.example", protocol: "other", script_name: "/elsewhere", relative_url_root: "/elsewhere" } }
  let(:effort) { efforts(:hardrock_2014_finished_first) }
  let(:event) { events(:hardrock_2014) }
  let(:html) { response.parsed_body }
  let(:hrefs) { html.css("a[href]").pluck("href") }

  def expect_no_foreign_links
    expect(hrefs.grep(/other|elsewhere/)).to be_empty
  end

  it "points the refresh link at the same page" do
    get effort_path(effort, sort: "name"), params: url_options

    expect(html.at_css("#refresh-button")["href"]).to eq(effort_path(effort, sort: "name"))
    expect_no_foreign_links
  end

  %w[/event_groups /organizations /people].each do |path|
    it "points the pager on #{path} at the next page of the same list" do
      get path, params: url_options.merge(per_page: 1, filter: { search: "colorado" })

      expect(html.at_css("#pager a")["href"]).to start_with("#{path}?").and include("page=2")
      expect_no_foreign_links
    end
  end

  it "points links on the spread page at this site" do
    get spread_event_path(event), params: url_options.merge(filter: { search: "x" })

    expect(response).to have_http_status(:ok)
    expect_no_foreign_links
  end

  it "redirects a numeric id to the friendly url on this site" do
    get effort_path(effort.id), params: url_options

    expect(response).to redirect_to(effort_path(effort))
  end
end
