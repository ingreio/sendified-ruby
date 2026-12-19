require "openssl"

module Sendified
  # Without a replay window, captured signed requests can be replayed indefinitely.
  # 300 seconds tolerates normal clock skew and retries. Use a custom value or nil to disable.
  DEFAULT_WEBHOOK_TOLERANCE = 300

  class WebhookError < StandardError
    attr_reader :code

    def initialize(code)
      super(code)
      @code = code
    end
  end

  def self.verify_webhook(payload, signature, secret, tolerance: DEFAULT_WEBHOOK_TOLERANCE)
    verify_webhook_at(payload, signature, secret, now: Time.now.to_i, tolerance: tolerance)
  end

  def self.verify_webhook_at(payload, signature, secret, now:, tolerance: DEFAULT_WEBHOOK_TOLERANCE)
    invalid = "invalid_signature"
    raise WebhookError, invalid if secret.nil? || secret.empty? || signature.nil? || signature.empty?

    timestamp = nil
    signatures = []
    signature.split(",").each do |part|
      key, _, value = part.strip.partition("=")
      case key
      when "t"
        if !value.match?(/\A-?[0-9]+\z/) || (timestamp && timestamp != value)
          raise WebhookError, invalid
        end
        timestamp = value
      when "v1"
        signatures << [value].pack("H*") if value.match?(/\A[0-9a-fA-F]{64}\z/)
      end
    end
    raise WebhookError, invalid if timestamp.nil? || signatures.empty?

    expected = OpenSSL::HMAC.digest("SHA256", secret, "#{timestamp}.".b + payload.b)
    raise WebhookError, invalid unless signatures.any? { |sig| OpenSSL.fixed_length_secure_compare(expected, sig) }

    if tolerance && tolerance >= 0 && (now - timestamp.to_i).abs > tolerance
      raise WebhookError, "timestamp_expired"
    end
  end
end
