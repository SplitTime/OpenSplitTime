require "rails_helper"

RSpec.describe LinkParams do
  describe ".from" do
    subject(:result) { described_class.from(request) }

    let(:request) { instance_double(ActionDispatch::Request, params: params) }

    context "with ordinary parameters" do
      let(:params) { { "controller" => "people", "action" => "index", "sort" => "name", "filter" => { "search" => "x" } } }

      it "keeps them" do
        expect(result).to eq(params)
      end
    end

    context "with URL options" do
      let(:params) do
        %w[host protocol port subdomain domain tld_length script_name original_script_name relative_url_root only_path
           trailing_slash anchor params user password use_route path_params _recall].index_with("x").merge("sort" => "name")
      end

      it "removes them" do
        expect(result).to eq("sort" => "name")
      end
    end

    context "with symbol keys" do
      let(:params) { { host: "other.example", sort: "name" } }

      it "removes URL options" do
        expect(result).to eq("sort" => "name")
      end
    end
  end

  it "is used wherever the app passes the request's parameters on" do
    single_value = /request\.(params|query_parameters)(\[|\.except\(\*LinkParams::URL_OPTIONS\))/
    offenses = Rails.root.glob("app/**/*.{rb,erb}").excluding(Rails.root.join("app/values/link_params.rb")).flat_map do |path|
      path.readlines.grep(/request\.(params|query_parameters)/).grep_v(single_value).map do |line|
        "#{path.relative_path_from(Rails.root)}: #{line.strip}"
      end
    end

    expect(offenses).to be_empty
  end
end
