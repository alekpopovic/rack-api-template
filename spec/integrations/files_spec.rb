# frozen_string_literal: true

if ENV["BUNDLE_WITH"].to_s.include?("integrations")
  require "aws-sdk-s3"
  RSpec.describe(RackApi::Files) do
    it "preserves multipart progress and restricts object versions to the tenant" do
      s3 = Aws::S3::Client.new(stub_responses: true)
      files = described_class.new("shop", bucket: "private-bucket", client: s3)
      allow(files).to(receive(:run!).and_return(true))
      id = SecureRandom.hex
      s3.stub_responses(:upload_part, RuntimeError.new("offline"), { etag: "part" })
      expect { files.upload("README.md", id) }.to(raise_error("offline"))
      files.upload("README.md", id, resume: true)
      expect(s3.api_requests.count { |entry| entry[:operation_name] == :create_multipart_upload }).to(eq(1))
      expect(files.versions).to(eq([]))
      expect(files.restore(id, "v1")).to(eq(restored: id))
      expect(s3.api_requests.last[:params][:key]).to(eq("managed/shop/#{id}"))
      expect(files.abandoned).to(eq(0))
      expect { files.restore("../other", "v1") }.to(raise_error(ArgumentError))
    end
  end
end
