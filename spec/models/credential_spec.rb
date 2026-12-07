# frozen_string_literal: true

require "rails_helper"

RSpec.describe Credential do
  describe "#use" do
    let(:credential) { create(:credential, type: "SMTP") }

    it "records when the credential was last used" do
      credential.use
      expect(credential.reload.last_used_at).to be_within(5.seconds).of(Time.current)
    end

    it "does not raise when the update hits a database deadlock" do
      allow(credential).to receive(:update_column).and_raise(ActiveRecord::Deadlocked, "Deadlock found when trying to get lock")
      expect { credential.use }.not_to raise_error
    end

    it "raises other database errors" do
      allow(credential).to receive(:update_column).and_raise(ActiveRecord::ConnectionNotEstablished)
      expect { credential.use }.to raise_error(ActiveRecord::ConnectionNotEstablished)
    end
  end
end
