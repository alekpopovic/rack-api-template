# frozen_string_literal: true

module RackApi
  class Realtime
    def initialize(tenant, subject)
      @tenant = "tenant:#{Digest::SHA256.hexdigest(tenant)[0, 40]}"
      @user = Digest::SHA256.hexdigest(JSON.generate([tenant, subject]))[0, 40]
    end

    def issue(key)
      require "jwt"
      claims = { sub: @user, channels: [@tenant, "personal:#{@user}"], exp: Time.now.to_i + 300 }
      { token: JWT.encode(claims, key, "HS256"), expires_at: claims[:exp] }
    end

    def notify(data, broadcast: false, connection: nil)
      require "faraday"
      connection ||= Faraday.new(url: ENV.fetch("REALTIME_URL"), request: { timeout: 3, open_timeout: 2 })
      channel = broadcast ? @tenant : "personal:#{@user}"
      headers = { "X-API-Key" => ENV.fetch("CENTRIFUGO_HTTP_API_KEY"), "Content-Type" => "application/json" }
      response = connection.post("/api/publish", JSON.generate(channel: channel, data: data), headers)
      raise "Notification failed" unless response.success? && JSON.parse(response.body).key?("result")

      true
    end
  end
end
