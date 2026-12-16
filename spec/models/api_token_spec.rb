require "rails_helper"

RSpec.describe ApiToken do
  let(:user) { users(:admin_user) }

  def create_token(**attributes)
    described_class.create!(user: user, name: "Claude Code", **attributes)
  end

  describe "token generation" do
    subject { create_token }

    it "gives the creating instance a prefixed plaintext token" do
      expect(subject.plaintext_token).to match(/\Aost_[1-9A-HJ-NP-Za-km-z]{32}\z/)
    end

    it "stores only the SHA-256 digest of the token" do
      expect(subject.token_digest).to eq(OpenSSL::Digest::SHA256.hexdigest(subject.plaintext_token))
      expect(subject.attributes.values).not_to include(subject.plaintext_token)
    end

    it "cannot recover the plaintext token once reloaded" do
      expect(described_class.find(subject.id).plaintext_token).to be_nil
    end

    it "generates a different token each time" do
      expect(create_token.plaintext_token).not_to eq(create_token.plaintext_token)
    end

    it "keeps the digest when the token is updated" do
      digest = subject.token_digest
      subject.update!(name: "Renamed")
      expect(subject.reload.token_digest).to eq(digest)
    end

    it "defaults to read only" do
      expect(subject.scopes).to eq(["read"])
    end
  end

  describe "validations" do
    it "requires a name" do
      token = described_class.new(user: user, name: " ")
      expect(token).not_to be_valid
      expect(token.errors.full_messages).to include("Name can't be blank")
    end

    it "limits the name to 100 characters" do
      expect(described_class.new(user: user, name: "x" * 101)).not_to be_valid
    end

    it "accepts the read and write scopes" do
      expect(described_class.new(user: user, name: "CLI", scopes: %w[read write])).to be_valid
    end

    it "rejects an unknown scope" do
      token = described_class.new(user: user, name: "CLI", scopes: %w[read admin])
      expect(token).not_to be_valid
      expect(token.errors.full_messages).to include("Scopes include unknown scopes: admin")
    end

    it "requires at least one scope" do
      token = described_class.new(user: user, name: "CLI", scopes: [])
      expect(token).not_to be_valid
      expect(token.errors.full_messages).to include("Scopes must include at least one scope")
    end

    it "rejects an expiry in the past on create" do
      token = described_class.new(user: user, name: "CLI", expires_at: 1.minute.ago)
      expect(token).not_to be_valid
      expect(token.errors.full_messages).to include("Expires at must be in the future")
    end
  end

  describe ".authenticate" do
    let(:result) { described_class.authenticate(plaintext) }

    context "with an active token" do
      let(:plaintext) { "ost_adminLaptopFixtureToken" }

      it { expect(result).to eq(api_tokens(:admin_laptop)) }
    end

    context "with a revoked token" do
      let(:plaintext) { "ost_adminRevokedFixtureToken" }

      it { expect(result).to be_nil }
    end

    context "with an unknown token" do
      let(:plaintext) { "ost_notARealToken" }

      it { expect(result).to be_nil }
    end

    context "with a blank token" do
      let(:plaintext) { "" }

      it { expect(result).to be_nil }
    end

    context "with a nil token" do
      let(:plaintext) { nil }

      it { expect(result).to be_nil }
    end

    context "with a token that has an expiry" do
      let(:plaintext) { "ost_adminLaptopFixtureToken" }

      before { api_tokens(:admin_laptop).update!(expires_at: 1.day.from_now) }

      it "finds it before expiry and not after" do
        expect(result).to eq(api_tokens(:admin_laptop))
        travel_to(2.days.from_now) { expect(described_class.authenticate(plaintext)).to be_nil }
      end
    end
  end

  describe "#expires_in=" do
    it "sets the expiry from now for each choice" do
      freeze_time do
        expect(described_class.new(expires_in: "30d").expires_at).to eq(30.days.from_now)
        expect(described_class.new(expires_in: "90d").expires_at).to eq(90.days.from_now)
        expect(described_class.new(expires_in: "1y").expires_at).to eq(1.year.from_now)
      end
    end

    it "clears the expiry for never" do
      expect(described_class.new(expires_at: 1.day.from_now, expires_in: "never").expires_at).to be_nil
    end

    it "rejects an unknown choice without setting an expiry" do
      token = described_class.new(user: user, name: "CLI", expires_in: "forever")
      expect(token.expires_at).to be_nil
      expect(token).not_to be_valid
      expect(token.errors.full_messages).to include("Expires in is not a valid choice")
    end

    it "has a label for every choice" do
      described_class::EXPIRY_CHOICES.each_key do |code|
        expect(I18n.t("user_settings.api_tokens.expiry_choices.#{code}", raise: true)).to be_present
      end
    end
  end

  describe "#access=" do
    it "sets read only scopes from the read code" do
      expect(create_token(access: "read").scopes).to eq(%w[read])
    end

    it "sets read and write scopes from the read_write code" do
      expect(create_token(access: "read_write").scopes).to eq(%w[read write])
    end

    it "refuses a code it doesn't offer" do
      token = described_class.new(user: user, name: "CLI", access: "admin")
      expect(token).not_to be_valid
      expect(token.errors.full_messages).to include("Access is not a valid choice")
    end

    it "has a label for every choice" do
      described_class::ACCESS_CHOICES.each_key do |code|
        expect(I18n.t("user_settings.api_tokens.access_choices.#{code}", raise: true)).to be_present
      end
    end
  end

  describe "status" do
    subject(:token) { api_tokens(:admin_laptop) }

    it "is active when neither revoked nor expired" do
      expect(token).to be_active
      expect(token).not_to be_revoked
      expect(token).not_to be_expired
    end

    it "is expired and inactive after its expiry" do
      token.update!(expires_at: 1.day.from_now)

      travel_to(2.days.from_now) do
        expect(token).to be_expired
        expect(token).not_to be_active
      end
    end

    it "is revoked and inactive once revoked" do
      expect(api_tokens(:admin_revoked)).to be_revoked
      expect(api_tokens(:admin_revoked)).not_to be_active
    end
  end

  describe ".active_first" do
    it "lists active tokens before revoked and expired ones, newest first within each group" do
      expired = api_tokens(:admin_laptop)
      expired.update_column(:expires_at, 1.minute.ago)
      new_active = create_token

      expect(user.api_tokens.active_first).to eq([new_active, api_tokens(:admin_revoked), expired])
    end
  end

  describe "the created email" do
    it "emails the owner once when a token is created" do
      expect { create_token }
        .to have_enqueued_mail(AccountSecurityMailer, :api_token_created).once
    end

    it "sends nothing when a token is updated or revoked" do
      token = api_tokens(:admin_laptop)

      expect do
        token.update!(name: "Renamed")
        token.revoke!
      end.not_to have_enqueued_mail(AccountSecurityMailer, :api_token_created)
    end
  end

  describe "#revoke!" do
    subject(:token) { api_tokens(:admin_laptop) }

    it "revokes the token" do
      freeze_time do
        token.revoke!
        expect(token.reload.revoked_at).to eq(Time.current)
        expect(token).not_to be_active
      end
    end

    it "keeps the original revocation time when called again" do
      token = api_tokens(:admin_revoked)
      first_revoked_at = token.revoked_at
      token.revoke!
      expect(token.reload.revoked_at).to eq(first_revoked_at)
    end
  end

  describe "#scope?" do
    subject(:token) { api_tokens(:admin_laptop) }

    it "accepts a string or a symbol" do
      expect(token.scope?(:read)).to be(true)
      expect(token.scope?("read")).to be(true)
      expect(token.scope?(:write)).to be(false)
    end
  end

  describe "#touch_last_used!" do
    subject(:token) { api_tokens(:admin_laptop) }

    it "records the first use" do
      freeze_time do
        token.touch_last_used!
        expect(token.reload.last_used_at).to eq(Time.current)
      end
    end

    it "does not write again within the throttle window" do
      token.touch_last_used!
      first_use = token.reload.last_used_at
      travel_to(described_class::LAST_USED_THROTTLE.from_now - 1.second) { token.touch_last_used! }
      expect(token.reload.last_used_at).to eq(first_use)
    end

    it "writes again once the throttle window has passed" do
      token.touch_last_used!
      later = described_class::LAST_USED_THROTTLE.from_now + 1.second
      travel_to(later) do
        token.touch_last_used!
        expect(token.reload.last_used_at).to be_within(1.second).of(later)
      end
    end

    it "does not change updated_at" do
      updated_at = token.updated_at
      travel_to(1.hour.from_now) { token.touch_last_used! }
      expect(token.reload.updated_at).to eq(updated_at)
    end
  end

  describe "when the user is destroyed" do
    it "destroys the user's tokens" do
      token = api_tokens(:third_user_laptop)
      users(:third_user).destroy!
      expect(described_class.exists?(token.id)).to be(false)
    end
  end
end
