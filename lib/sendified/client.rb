require "base64"
require "json"
require "net/http"
require "time"
require "uri"

module Sendified
  DEFAULT_BASE_URL = "https://api.sendified.com"

  class Client
    attr_reader :emails, :push, :messages

    def initialize(api_key, base_url: DEFAULT_BASE_URL, &configure_http)
      @api_key = api_key
      @base_url = base_url.sub(%r{/+\z}, "")
      @base_url = DEFAULT_BASE_URL if @base_url.empty?
      @configure_http = configure_http
      @emails = Emails.new(method(:request))
      @push = Push.new(method(:request))
      @messages = Messages.new(method(:request))
    end

    private

    def request(method, path, body = nil)
      uri = URI(@base_url + path)
      headers = {"Authorization" => "Bearer #{@api_key}", "Accept" => "application/json"}
      if body
        key = body.delete("idempotencyKey")
        headers["Idempotency-Key"] = key unless key.nil? || key.empty?
        headers["Content-Type"] = "application/json"
      end
      request = method.new(uri, headers)
      request.body = JSON.generate(body) if body
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = http.read_timeout = http.write_timeout = nil
      @configure_http&.call(http)
      response = http.request(request)
      return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)

      detail = begin
        JSON.parse(response.body.to_s)
      rescue JSON::ParserError
        {}
      end
      detail = {} unless detail.is_a?(Hash)
      fallback = detail["retryAfter"]
      seconds = retry_after_seconds(response["Retry-After"]&.strip, Time.now)
      seconds = fallback if seconds.nil? && fallback.is_a?(Integer) && fallback >= 0
      raise Error.new(response.code.to_i, detail, seconds)
    end

    def retry_after_seconds(value, now)
      return if value.nil?
      return value.to_i if value.match?(/\A[0-9]+\z/)

      [(Time.httpdate(value) - now).to_i, 0].max
    rescue ArgumentError
      nil
    end

    class Emails
      def initialize(request)
        @request = request
      end

      def send(input)
        body = input.transform_keys(&:to_s)
        if body["attachments"]
          body["attachments"] = body["attachments"].map do |input_attachment|
            attachment = input_attachment.transform_keys(&:to_s)
            content = attachment.fetch("content")
            attachment["content"] = Base64.strict_encode64(content) if content.encoding == Encoding::BINARY
            attachment
          end
        end
        @request.call(Net::HTTP::Post, "/v1/emails", body)
      end
    end

    class Push
      def initialize(request)
        @request = request
      end

      def send(input)
        @request.call(Net::HTTP::Post, "/v1/push", input.transform_keys(&:to_s))
      end
    end

    class Messages
      def initialize(request)
        @request = request
      end

      def get(id)
        escaped = URI.encode_www_form_component(id).gsub("+", "%20").gsub("*", "%2A")
        @request.call(Net::HTTP::Get, "/v1/messages/#{escaped}")
      end
    end
  end
end
