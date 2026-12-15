# frozen_string_literal: true

require "openssl"
require "base64"

module RackApi
  class FieldCipher
    def initialize(path, fields)
      @path = path
      @fields = fields
      raise ArgumentError, "Configure encrypted fields and keyring together" unless @fields.empty? == @path.nil?
    end

    def encode(data, tenant, id)
      transform(data, tenant, id, true)
    end

    def decode(row, tenant)
      return row if !row || @fields.empty?

      row.merge(payload: transform(row[:payload], tenant, row.fetch(:external_id), false))
    end

    private

    def transform(data, tenant, id, encrypt)
      return data if @fields.empty? || !data.respond_to?(:to_hash)

      ring = JSON.parse(File.binread(@path))
      result = data.to_hash.dup
      @fields.each do |field|
        next unless result.key?(field)

        value = result[field]
        key_id = encrypt ? ring.fetch("active") : value.fetch("kid")
        key = Base64.strict_decode64(ring.fetch("keys").fetch(key_id))
        cipher = OpenSSL::Cipher.new("aes-256-gcm")
        encrypt ? cipher.encrypt : cipher.decrypt
        cipher.key = key
        nonce = encrypt ? SecureRandom.random_bytes(12) : Base64.strict_decode64(value.fetch("iv"))
        cipher.iv = nonce
        unless encrypt
          tag = Base64.strict_decode64(value.fetch("tag"))
          raise ArgumentError unless tag.bytesize == 16

          cipher.auth_tag = tag
        end
        cipher.auth_data = JSON.generate([tenant, id, field, key_id])
        if encrypt
          bytes = cipher.update(JSON.generate(value)) + cipher.final
          result[field] = { "kid" => key_id, "iv" => Base64.strict_encode64(nonce),
            "tag" => Base64.strict_encode64(cipher.auth_tag), "data" => Base64.strict_encode64(bytes) }
        else
          result[field] = JSON.parse(cipher.update(Base64.strict_decode64(value.fetch("data"))) + cipher.final)
        end
      end
      result
    rescue StandardError
      raise Errors::RequestError.new("Encrypted field unavailable", status: 503, code: "FIELD_UNAVAILABLE"), cause: nil
    end
  end
end
