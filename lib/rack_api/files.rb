# frozen_string_literal: true

require "tmpdir"

module RackApi
  class Files
    PART = 8 * 1024 * 1024

    def initialize(tenant, client: nil, bucket: ENV.fetch("S3_BUCKET"))
      raise ArgumentError unless tenant.match?(/\A[\w-]{1,64}\z/)

      require "aws-sdk-s3"
      @tenant = tenant
      @prefix = "managed/#{tenant}/"
      @s3 = client || Aws::S3::Client.new(force_path_style: ENV.key?("AWS_ENDPOINT_URL_S3"))
      @bucket = bucket
    end

    def versions
      @s3.list_object_versions(bucket: @bucket, prefix: @prefix, max_keys: 100).versions.map do |row|
        { key: row.key, version: row.version_id, size: row.size, latest: row.is_latest, modified: row.last_modified }
      end
    end

    def restore(id, version)
      raise ArgumentError unless id.match?(/\A[\w.-]{1,120}\z/) && version.match?(/\A[\w.-]{1,256}\z/)

      key = @prefix + id
      @s3.copy_object(bucket: @bucket, key: key, copy_source: "#{@bucket}/#{key}?versionId=#{version}")
      { restored: id }
    end

    def abandoned(commit: false)
      count = 0
      @s3.list_multipart_uploads(bucket: @bucket, prefix: @prefix).each_page do |page|
        page.uploads.each do |item|
          next if item.initiated > Time.now - 604_800

          @s3.abort_multipart_upload(bucket: @bucket, key: item.key, upload_id: item.upload_id) if commit
          count += 1
        end
      end
      count
    end

    def upload(path, id, images: false, resume: nil)
      raise ArgumentError unless id.match?(/\A[\w-]{1,100}\z/) && File.file?(path) && File.size(path).positive?

      Dir.mktmpdir do |dir|
        source = File.join(dir, "input")
        FileUtils.cp(path, source)
        run!("clamdscan", "--fdpass", "--no-summary", source)
        digest = Digest::SHA256.file(source).hexdigest
        settings = RackApi.settings
        settings.plans[@tenant]&.charge(settings.app_name, bytes: File.size(source)) unless resume
        multipart(source, @prefix + id, digest, resume)
        return [] unless images

        %w[webp avif].map do |format|
          output = File.join(dir, "preview.#{format}")
          run!("vipsthumbnail", source, "--size", "480x480", "--output", "#{output}[strip]")
          key = "#{@prefix}#{id}.#{format}"
          File.open(output, "rb") { |io| @s3.put_object(bucket: @bucket, key: key, body: io, content_type: "image/#{format}") }
          "#{ENV.fetch("CDN_ORIGIN", "").delete_suffix("/")}/#{key}"
        end
      end
    end

    private

    def run!(*command)
      raise "File processing failed" unless system(*command, out: File::NULL, err: File::NULL)
    end

    def multipart(path, key, digest, resume)
      object = { bucket: @bucket, key: key }
      checkpoint = "tmp/upload-#{Digest::SHA256.hexdigest([@bucket, key, digest].join("/"))}.json"
      raise ArgumentError if resume && !File.exist?(checkpoint)

      id = resume ? JSON.parse(File.read(checkpoint)).fetch("id") : @s3.create_multipart_upload(**object).upload_id
      File.write(checkpoint, JSON.generate(id: id), mode: "w", perm: 0o600)
      object[:upload_id] = id
      parts = []
      @s3.list_parts(**object).each_page { |page| parts.concat(page.parts.map { |part| { part_number: part.part_number, etag: part.etag } }) }
      File.open(path, "rb") do |io|
        number = 0
        while (bytes = io.read(PART))
          number += 1
          next if parts.any? { |part| part[:part_number] == number }

          response = @s3.upload_part(**object, part_number: number, body: bytes)
          parts << { part_number: number, etag: response.etag }
        end
      end
      @s3.complete_multipart_upload(**object, multipart_upload: { parts: parts.sort_by { |part| part[:part_number] } })
      File.delete(checkpoint)
    end
  end
end
