require "minitest/autorun"
require "socket"
require "sendified"

class SendifiedTest < Minitest::Test
  VECTORS = JSON.parse(File.read(File.expand_path("../testdata/vectors.json", __dir__)))

  def test_retry_after_http_date_formats
    client = Sendified::Client.new("conformance-key")
    now = Time.utc(1994, 11, 6, 8, 49, 7)
    ["Sun, 06 Nov 1994 08:49:37 GMT", "Sunday, 06-Nov-94 08:49:37 GMT",
     "Sun Nov  6 08:49:37 1994"].each do |header|
      assert_equal 30, client.send(:retry_after_seconds, header, now)
    end
    assert_nil client.send(:retry_after_seconds, "-30", now)
  end

  def test_http_conformance
    TCPServer.open("127.0.0.1", 0) do |server|
      client = Sendified::Client.new("conformance-key", base_url: "http://127.0.0.1:#{server.addr[1]}//")
      VECTORS.fetch("http").each do |vector|
        expected = vector.fetch("request")
        response = vector.fetch("response")
        listener = Thread.new do
          socket = server.accept
          begin
            method, path = socket.gets.split
            headers = {}
            while (line = socket.gets) && line != "\r\n"
              name, value = line.split(":", 2)
              headers[name.downcase] = value.strip
            end
            size = headers.fetch("content-length", "0").to_i
            body = JSON.parse(socket.read(size)) if size.positive?
            reply = JSON.generate(response.fetch("body"))
            socket.write("HTTP/1.1 #{response.fetch("status")} Fixture\r\n")
            response.fetch("headers").each { |name, value| socket.write("#{name}: #{value}\r\n") }
            socket.write("Content-Type: application/json\r\nContent-Length: #{reply.bytesize}\r\nConnection: close\r\n\r\n#{reply}")
            [method, path, headers, body]
          ensure
            socket.close
          end
        end
        begin
          operation = -> { call_client(client, vector) }
          if response.fetch("status") < 300
            assert_equal response.fetch("body"), operation.call, vector.fetch("name")
          else
            assert_http_error(vector, assert_raises(Sendified::Error, &operation))
          end
          method, path, headers, body = listener.value
          assert_equal expected.fetch("method"), method
          assert_equal expected.fetch("path"), path
          assert_optional expected["body"], body
          %w[Authorization Accept Idempotency-Key Content-Type].each do |name|
            assert_optional expected.fetch("headers")[name], headers[name.downcase]
          end
        ensure
          listener.kill if listener.alive?
          listener.join
        end
      end
    end
  end

  def test_webhook_conformance
    webhook = VECTORS.fetch("webhook")
    webhook.fetch("cases").each do |vector|
      options = {now: vector.fetch("now")}
      options[:tolerance] = vector.fetch("toleranceSeconds") if vector.key?("toleranceSeconds")
      payload = vector.fetch("payload", webhook.fetch("payload"))
      operation = -> { Sendified.verify_webhook_at(payload, vector.fetch("signature"), webhook.fetch("secret"), **options) }
      if vector.key?("error")
        error = assert_raises(Sendified::WebhookError, vector.fetch("name"), &operation)
        assert_equal vector.fetch("error"), error.code
      else
        assert_nil operation.call, vector.fetch("name")
      end
    end
    Sendified.verify_webhook(webhook.fetch("payload"), webhook.fetch("cases").first.fetch("signature"),
                            webhook.fetch("secret"), tolerance: nil)
  end

  private

  def call_client(client, vector)
    return client.messages.get(vector.fetch("messageId")) if vector.key?("messageId")

    request = vector.fetch("request")
    body = request.fetch("body").dup
    key = request.fetch("headers")["Idempotency-Key"]
    body["idempotencyKey"] = key if key
    if vector.key?("attachmentBytes")
      raw, *encoded = body.fetch("attachments")
      body["attachments"] = [raw.merge("content" => vector.fetch("attachmentBytes").pack("C*")), *encoded]
    end
    service = request.fetch("path") == "/v1/emails" ? client.emails : client.push
    service.send(body)
  end

  def assert_http_error(vector, error)
    response = vector.fetch("response")
    body = response.fetch("body")
    assert_equal response.fetch("status"), error.status
    assert_equal body.fetch("error"), error.code
    assert_optional body["reason"], error.reason
    assert_optional body["id"], error.id
    assert_optional body["suppressed"], error.suppressed
    assert_optional vector["retryAfter"], error.retry_after
    assert_equal response.fetch("status") == 410, error.is_invalid_token
  end

  def assert_optional(expected, actual)
    expected.nil? ? assert_nil(actual) : assert_equal(expected, actual)
  end
end
