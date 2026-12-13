require "rails_helper"

RSpec.describe "Effort URLs that are not the current slug" do
  let(:effort) { efforts(:hardrock_2014_finished_first) }
  let!(:old_slug) { effort.slug }

  before do
    # Fixtures skip friendly_id callbacks, so the original slug is not yet in history.
    effort.slugs.find_or_create_by!(slug: old_slug)
    effort.update!(first_name: "Renamed")
  end

  it "gives the effort a new slug and keeps the old one in history" do
    expect(effort.slug).not_to eq(old_slug)
    expect(Effort.friendly.find(old_slug)).to eq(effort)
  end

  context "with a browser Accept header" do
    let(:headers) { { "Accept" => "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" } }

    it "redirects an old slug permanently to the current slug" do
      get "/efforts/#{old_slug}", headers: headers

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to("/efforts/#{effort.slug}")
    end

    it "redirects a numeric id permanently to the current slug" do
      get "/efforts/#{effort.id}", headers: headers

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to("/efforts/#{effort.slug}")
    end
  end

  context "with a wildcard Accept header" do
    let(:headers) { { "Accept" => "*/*" } }

    it "redirects an old slug permanently to the current slug" do
      get "/efforts/#{old_slug}", headers: headers

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to("/efforts/#{effort.slug}")
    end

    it "redirects a numeric id permanently to the current slug" do
      get "/efforts/#{effort.id}", headers: headers

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to("/efforts/#{effort.slug}")
    end
  end

  context "with a JSON Accept header" do
    it "does not redirect" do
      get "/efforts/#{effort.id}", headers: { "Accept" => "application/json" }

      expect(response).not_to have_http_status(:moved_permanently)
    end
  end
end
