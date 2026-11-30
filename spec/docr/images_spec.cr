require "../spec_helper"

describe Docr::Images do
  it "returns false for a missing image and keeps the client usable" do
    pending!("Docker not available") unless Docr::Client.available?

    client = Docr::Client.new

    # A 404 used to make HTTP::Client retry the request and raise
    # "This HTTP::Client cannot be reconnected".
    client.images.exists?("werk-nonexistent-image:does-not-exist").should be_false
    client.images.exists?("werk-nonexistent-image:does-not-exist").should be_false
  end
end
