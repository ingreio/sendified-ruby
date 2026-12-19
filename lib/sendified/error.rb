module Sendified
  class Error < StandardError
    attr_reader :status, :code, :reason, :id, :suppressed, :retry_after

    def initialize(status, detail, retry_after)
      @status = status
      @code = detail.fetch("error", "") || ""
      @reason = detail["reason"]
      @id = detail["id"]
      @suppressed = detail["suppressed"]
      @retry_after = retry_after
      super(["Sendified HTTP #{status}", code, reason].reject { |part| part.nil? || part.empty? }.join(" "))
    end

    def is_invalid_token
      status == 410
    end

    alias_method :invalid_token?, :is_invalid_token
  end
end
