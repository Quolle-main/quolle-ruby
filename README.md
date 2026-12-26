# Quolle Ruby SDK

Official Ruby client for the [Quolle](https://quolle.com) email API.

## Install

```bash
gem install quolle
```

Or in your Gemfile:

```ruby
gem "quolle"
```

Requires Ruby 3.3+. No third-party dependencies.

## Quick start

```ruby
require "quolle"

quolle = Quolle.new(api_key: "qle_...") # or set QUOLLE_API_KEY

result = quolle.emails.send(
  from: "hello@mail.yourdomain.com",
  to: "customer@example.com",
  subject: "Welcome!",
  html: "<h1>Thanks for signing up</h1>"
)

puts "Queued: #{result['id']}"
```

`emails.create(...)` does exactly the same thing and doesn't shadow Ruby's
`Object#send`, so prefer it if you use `send` for dynamic dispatch. Pass
`type: "marketing"` for marketing mail (adds unsubscribe headers); the default
is transactional.

## Sending

### Multiple recipients

```ruby
quolle.emails.send(
  from: "hello@mail.yourdomain.com",
  to: ["a@example.com", "b@example.com"],
  subject: "Announcement",
  html: "<p>Hello everyone</p>"
)
```

### Copies, reply-to and headers

```ruby
quolle.emails.send(
  from: "hello@mail.yourdomain.com",
  to: "ada@example.com",
  cc: "accounts@example.com",                    # to + cc + bcc: at most 50 addresses
  bcc: ["audit@yourdomain.com"],
  reply_to: ["support@yourdomain.com", "ada.manager@yourdomain.com"], # up to 10
  headers: { "X-Entity-Ref-ID" => "order-1042" }, # up to 12 of your own headers
  topic_id: "topic_product_news",                # skipped if the contact opted out of it
  subject: "Your order",
  html: "<p>…</p>"
)
```

`cc` and `bcc` aren't accepted by `send_batch`.

### Templates

```ruby
quolle.emails.send(
  from: "hello@mail.yourdomain.com",
  to: "customer@example.com",
  template: "welcome-email",
  variables: { firstName: "Amaka", planName: "Starter" }
)
```

### Scheduled send

```ruby
quolle.emails.send(
  from: "hello@mail.yourdomain.com",
  to: "customer@example.com",
  subject: "Your weekly digest",
  html: "<p>Here's what happened this week.</p>",
  scheduled_at: "2026-12-25T09:00:00.000Z"
)
```

### Idempotency

```ruby
quolle.emails.send(
  from: "billing@mail.yourdomain.com",
  to: "customer@example.com",
  subject: "Invoice #1234",
  html: "<p>Your invoice is attached.</p>",
  idempotency_key: "order_invoice_12345"
)
```

### Batch

Up to 100 emails in one all-or-nothing request:

```ruby
result = quolle.emails.send_batch([
  { from: "hello@mail.yourdomain.com", to: "a@example.com", subject: "Hi Alice", html: "<p>Hi Alice</p>" },
  { from: "hello@mail.yourdomain.com", to: "b@example.com", subject: "Hi Bob", html: "<p>Hi Bob</p>" }
])
puts "Queued #{result['queued']}"
```

### Attachments

Pass `attachments:` — an array of hashes with `filename`, base64 `content`, and an
optional `contentType`. Up to 20 files, 10 MB total.

```ruby
require "base64"

quolle.emails.send(
  from: "billing@mail.yourdomain.com",
  to: "customer@example.com",
  subject: "Your invoice",
  html: "<p>Invoice attached.</p>",
  attachments: [
    {
      filename: "invoice.pdf",
      content: Base64.strict_encode64(File.binread("invoice.pdf")),
      contentType: "application/pdf"
    }
  ]
)
```

## Retrieve & cancel

```ruby
email = quolle.emails.get("a1b2c3d4-...")
puts email["status"] # queued | sending | sent | delivered | bounced | failed

quolle.emails.cancel("a1b2c3d4-...") # only while status == "scheduled"
quolle.emails.reschedule("a1b2c3d4-...", "2027-01-05T09:00:00Z") # move it instead

files = quolle.emails.attachments("a1b2c3d4-...")                # names, types and sizes it carried
link = quolle.emails.share("a1b2c3d4-...", expires_in_hours: 24) # link["url"]: a view-only page
```

## Error handling

```ruby
begin
  quolle.emails.send(
    from: "hello@mail.yourdomain.com", to: "customer@example.com",
    subject: "Welcome!", html: "<h1>Welcome</h1>"
  )
rescue Quolle::Error => e
  puts e.status_code # e.g. 402
  puts e.code        # e.g. "monthly_quota_exceeded" — branch on this
  puts e.message     # e.g. "Monthly limit reached"
  puts e.data        # extra fields, e.g. {"limit" => 3000}
end
```

## Testing your integration

Send to a reserved test address to simulate any outcome without touching your
sending reputation: `delivered@test.quolle.com`, `bounced@test.quolle.com`,
`complained@test.quolle.com`, `suppressed@test.quolle.com`.

## Verifying webhooks

Confirm an incoming webhook really came from Quolle. Pass the **raw** request body, the `Quolle-Signature` header, and your signing secret (`whsec_…`):

```ruby
begin
  event = quolle.webhooks.verify(
    request.body.read,                  # raw body
    request.env["HTTP_QUOLLE_SIGNATURE"],
    "whsec_your_signing_secret"
  )
  # event["event"] == "email.delivered"
rescue Quolle::Error
  halt 400
end
```

HMAC-SHA256 with a 5-minute timestamp window (replay protection).

## Domains, API keys and webhooks

These need a **full-access** API key. A sending-only key gets `403` with code `restricted_api_key`, so a key you ship in an app can't create keys or change your domains.

```ruby
# Domains
created = quolle.domains.create("mail.example.com")    # created["dnsRecords"] to publish
quolle.domains.verify(created["domain"]["id"])          # check DNS now
quolle.domains.list.each { |d| puts "#{d["domain"]} #{d["status"]}" }
quolle.domains.records(created["domain"]["id"], check: true) # each record's DNS status, and what was found

# API keys
new_key = quolle.api_keys.create(name: "web app", scope: "sending", domains: ["mail.example.com"])
puts new_key["key"]                                      # shown once
quolle.api_keys.rename(new_key["id"], "web app (old)")
quolle.api_keys.remove(new_key["id"])

# Every request made with your keys in the last 30 days
page = quolle.request_logs.list(status: "4xx", limit: 50)  # page["data"], page["has_more"]
older = quolle.request_logs.list(after: page["data"].last["id"])

# Webhook endpoints
hook = quolle.webhooks.create(url: "https://example.com/hooks/quolle", events: %w[email.delivered email.bounced])
# hook["secret"] (whsec_…) is shown once; store it for quolle.webhooks.verify(...)
quolle.webhooks.test(hook["id"])
quolle.webhooks.deliveries(hook["id"], status: "failed").each { |d| quolle.webhooks.redeliver(hook["id"], d["id"]) }
new_secret = quolle.webhooks.rotate_secret(hook["id"])["secret"]

# Tracking
quolle.domains.set_tracking(created["domain"]["id"], true)
quolle.domains.set_tracking_domain(created["domain"]["id"], "links.example.com")   # then verify_tracking_domain
```

## Contacts and lists

Everything from here on also needs a full-access key. Arguments are snake_case keywords; results are the API's JSON as hashes, so their keys are camelCase strings.

```ruby
list = quolle.contacts.lists.create("Newsletter")
quolle.contacts.lists.update(list["id"], double_opt_in: true, double_opt_in_from: "Acme <hello@mail.example.com>")

quolle.contacts.create(list["id"], email: "ada@example.com", first_name: "Ada", metadata: { plan: "pro" })
page = quolle.contacts.list(list["id"], page: 1, limit: 100)      # page["contacts"], page["pagination"]

# Import a CSV. `consent:` says how these people agreed to hear from you, and is
# required: bought, rented or scraped lists can't be imported. Extra columns
# become custom fields.
result = quolle.contacts.import(
  list["id"],
  file: "customers.csv",      # or csv: contents
  consent: "customers",       # signup_form | customers | event | other_opt_in
  typos: "fix"                # gamil.com -> gmail.com (default: skip them)
)
puts result["message"]

# A sign-up form for your website
form = quolle.contacts.lists.set_signup_form(list["id"], enabled: true, origins: ["https://example.com"])
puts form["embedHtml"]
```

A contact belongs to your account, once per address; lists group them. Methods that take a contact accept its id or its email address:

```ruby
quolle.contacts.add(email: "grace@example.com", list_ids: [list["id"]])   # or on no list at all
page = quolle.contacts.list_all(email: "example.com", limit: 100)         # then after: <last id>
grace = quolle.contacts.retrieve("grace@example.com")                     # with its lists and topic opt-outs
quolle.contacts.update(grace["id"], metadata: { plan: "pro", trial: nil }) # merged; nil removes a key
quolle.contacts.add_to_list(grace["id"], other_list["id"])
quolle.contacts.remove_from_list(grace["id"], list["id"])
quolle.contacts.segments(grace["id"])                                     # segments it matches now
quolle.contacts.delete(grace["id"])                                       # off every list

# Typed fields: a declared field's values must match its type
quolle.contacts.properties.create(key: "renewsOn", type: "date", description: "Next renewal")
# Each CSV import and what came of it
imports = quolle.contacts.imports.list["imports"]
```

Segments, topics, suppressions and the blocklist work the same way:

```ruby
pro = quolle.segments.create("Pro", rule)          # see quolle.segments.fields for what a rule can test
quolle.segments.preview(pro["rule"])               # { "total" => …, "sample" => […] }

quolle.topics.create("Product news")               # kinds of mail a contact can opt out of
quolle.suppressions.create("bounced@example.com")
quolle.suppressions.create_many(%w[a@example.com b@example.com]) # up to 100
result = quolle.suppressions.remove_many(["a@example.com"])      # result["failed"] says why
quolle.blocklist.create("competitor.example")      # an address or a whole domain
```

Settings that can be cleared (`text_body:`, `layout:`, `topic_id:`, `segment_id:`, `redirect_url:`, …) send `null` when passed `nil`, and are left alone when not passed.

## Campaigns

Marketing campaigns to a list (the API's `/v1/broadcasts`). They need a marketing plan and an approved account. Unsubscribed, bounced and complained addresses, and topic opt-outs, are left out automatically.

```ruby
draft = { list_id: list["id"], from: "Acme <news@mail.example.com>", subject: "Hi {{firstName}}", html: "<p>…</p>" }

check = quolle.campaigns.preflight(**draft)                    # check["ok"], check["issues"]
reach = quolle.campaigns.preview(list["id"], segment_id: pro["id"])
quolle.campaigns.test(to: "me@example.com", **draft)

sent = quolle.campaigns.create(
  **draft,
  segment_id: pro["id"],
  scheduled_at: "2027-01-05T09:00:00Z",
  idempotency_key: "jan-newsletter"                            # a retry can't send it twice
)

campaign = quolle.campaigns.get(sent["id"])                    # stats, dispatch, recipients
csv = quolle.campaigns.export_recipients(sent["id"], filter: "not_opened")
links = quolle.campaigns.links(sent["id"])["links"]              # what people clicked
File.binwrite("report.pdf", quolle.campaigns.report(sent["id"]))    # or format: "xlsx"
quolle.campaigns.cancel(sent["id"])
```

### Drafts

Save a campaign and send it later. Every field is optional until you send:

```ruby
d = quolle.campaigns.create_draft(name: "February promo", list_id: list["id"])
quolle.campaigns.update_draft(d["id"], subject: "February offers", html: "<p>…</p>", from: "Acme <news@mail.example.com>")
quolle.campaigns.get(d["id"])["draft"]                          # the saved content
quolle.campaigns.send_draft(d["id"], idempotency_key: "send-#{d["id"]}") # or scheduled_at:
copy = quolle.campaigns.duplicate(sent["id"])                   # any campaign, as a new draft
quolle.campaigns.delete_draft(copy["id"])
```

A draft that's missing something gets a `400` from `send_draft`, naming the fields, and stays a draft. `campaigns.list` takes `limit:`, `after:` and `before:`; `list_page` also returns `has_more`.

Start from a saved template: `t = quolle.campaigns.from_template(template_id)` gives its subject and HTML (layout included), and `unknownFields` lists merge tags no contact has. Pass `template_id: t["templateId"]` to `create` to record where it came from.

### Held campaigns

A campaign stopped part-way through is **held**: the people it hasn't reached yet wait, and `campaign["hold"]` says why. If `campaign["hold"]["resumable"]` is true, your account stopped it (an unpaid or lapsed marketing plan, a plan limit, a sending domain that stopped verifying); deal with that, then:

```ruby
quolle.campaigns.resume(campaign_id)   # re-checks the plan, limits and domain, then sends the rest
```

If a reason still stands, `resume` raises `Quolle::Error` with its `code` (e.g. `"subscription_past_due"`). A campaign Quolle held (spam complaints, bounces, a failed test batch) has `resumable` false: contact support, or `cancel` it to skip the rest.

## Offers and purchases

Give every person in a campaign their own coupon code, tell Quolle about your orders, and each campaign's report shows what it earned.

```ruby
# Quolle makes a unique code per recipient: XMAS-7KQ2MP4D
offer = quolle.offers.create(name: "Christmas gift", kind: "generated", description: "15% off your next order",
                             prefix: "XMAS", expires_at: "2026-12-31T23:59:59+01:00")["offer"]

# Or hand out your own codes, one per recipient
own = quolle.offers.create(name: "Free delivery", kind: "uploaded", codes: %w[SHIP-001 SHIP-002])["offer"]
quolle.offers.upload_codes(own["id"], more_codes)

# Each recipient's email shows their code where you put {{offerCode}}
quolle.campaigns.create(list_id: list_id, from: "news@acme.com", subject: "A gift for you",
                        html: "<p>Your code: {{offerCode}}</p>", offer_id: offer["id"])

# At checkout
check = quolle.offers.check_code("XMAS-7KQ2MP4D") # valid, reason, email, campaignId, ...
quolle.offers.redeem_code(check["code"], order_id: "1001") if check["valid"]

# Report each paid order. Safe to retry: the same order id is recorded once.
r = quolle.purchases.report(order_id: "1001", amount: 15_000, email: "ada@example.com", currency: "NGN",
                            code: "XMAS-7KQ2MP4D")
puts r["purchase"]["campaignId"], r["purchase"]["attributedBy"], r["duplicate"]

p quolle.campaigns.get(campaign_id)["revenue"] # purchases, buyers, revenue per currency, conversionRate
quolle.purchases.list(campaign_id: campaign_id)
quolle.purchases.refund("1001") # comes off revenue
```

A purchase counts for the campaign whose coupon code was used, otherwise for the last campaign the buyer clicked in the 7 days before buying.

## Automations

```ruby
sender = "Acme <hello@mail.example.com>"
welcome = quolle.automations.create(
  name: "Welcome series",
  steps: [
    { key: "start", type: "trigger", config: { on: "list", listId: list["id"] } },   # or on: event / date
    { key: "hello", type: "send_email", config: { template: "welcome", from: sender } },
    { key: "wait", type: "delay", config: { duration: "2d" } },
    { key: "tips", type: "send_email", config: { template: "getting-started", from: sender } }
  ],
  connections: [
    { from: "start", to: "hello" },
    { from: "hello", to: "wait" },
    { from: "wait", to: "tips" }
  ]
)
quolle.automations.test(welcome["id"], email: "me@example.com", send_to_me: true)
quolle.automations.enable(welcome["id"])

running = quolle.automations.runs(welcome["id"], status: "running")
quolle.automations.disable(welcome["id"])        # runs in progress finish
```

The step types are `Quolle::Resources::Automations::STEP_TYPES`. For the more involved ones (conditions, webhooks), build the automation in the dashboard and `get` it to see the config it uses.

## Templates

```ruby
quolle.templates.create(
  slug: "welcome",
  name: "Welcome",
  subject: "Welcome, {{name}}",
  body: "<p>Hi {{name}}, thanks for joining.</p>"     # Handlebars, checked when saved
)
quolle.emails.send(from: "Acme <hello@mail.example.com>", to: "ada@example.com", template: "welcome", variables: { name: "Ada" })

tpl = quolle.templates.list.find { |t| t["slug"] == "welcome" }
quolle.templates.update(tpl["id"], subject: "Welcome aboard, {{name}}")
history = quolle.templates.versions(tpl["id"])

copy = quolle.templates.duplicate(tpl["id"])          # a draft copy, "welcome-copy"
quolle.templates.update(copy["id"], body: "<p>…</p>")
quolle.templates.publish(copy["id"])                  # drafts can't be sent until published
```

## Anything else

`quolle.call(method, path, body:, query:)` reaches any API route with the same authentication, retries and errors:

```ruby
usage = quolle.call("GET", "/v1/usage")
```

## Automatic retries

Transient failures — HTTP 429 (rate limit) and 5xx, plus network errors — are retried automatically with exponential backoff, honoring the `Retry-After` header. To avoid double-sending, a POST is only retried on a 5xx/network error when you pass an idempotency key; a 429 is always safe to retry (the request was never processed). Quota limits are the exception: `daily_quota_exceeded` and `warmup_limit_exceeded` (and any `Retry-After` over 60 seconds) are raised immediately, because they reset at a fixed time, not in seconds; check `e.code` and queue the send for later. Tune with `max_retries:` on `Quolle.new` (default 3).

## License

MIT
