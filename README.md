# Sendified for Ruby

Requires Ruby 3.1 or newer. Build and install locally with `gem build sendified.gemspec` and `gem install ./sendified-1.0.0.gem`. The SDK has no runtime gem dependencies.

```ruby
require "sendified"

client = Sendified::Client.new(ENV.fetch("SENDIFIED_API_KEY"))
email = client.emails.send(
  from: "sender@example.com",
  to: ["reader@example.com"],
  subject: "Welcome",
  text: "Hello!",
  idempotencyKey: "welcome-123",
  attachments: [{filename: "note.txt", content: File.binread("note.txt")}]
)
push = client.push.send(
  platform: "apns", token: device_token, alert: {title: "Welcome", body: "Hello!"}
)
detail = client.messages.get(email.fetch("id"))
```

Request hashes use the API's JSON field names and responses have string keys. Pass attachment bytes as a binary string, as returned by `File.binread` or `String#b`. Pass pre-encoded base64 as a text string. `Sendified::Error` exposes `status`, `code`, `reason`, `id`, `suppressed`, `retry_after` and `invalid_token?`.

The client defaults to `https://api.sendified.com` with no SDK timeout. Override with `base_url:`. A block passed to the constructor can configure the `Net::HTTP` object before each request.

```ruby
Sendified.verify_webhook(raw_body, headers.fetch("Sendified-Signature"), webhook_secret)
```

Pass the original body bytes. A failed check raises `Sendified::WebhookError` with code `invalid_signature` or `timestamp_expired`. The default tolerance is 300 seconds in either direction. Set `tolerance:` to override it or pass `nil` to disable the time check. Use `Sendified.verify_webhook_at(..., now: unix_seconds)` for deterministic verification.
