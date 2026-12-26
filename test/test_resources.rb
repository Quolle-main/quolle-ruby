# frozen_string_literal: true

require "minitest/autorun"
require "json"
require "socket"
require "tmpdir"
require "quolle"

# Contacts, segments, topics, suppressions, blocklist, campaigns, automations,
# templates and domain tracking: each method hits the right route with the right body.
class ResourcesTest < Minitest::Test
  Resp = Struct.new(:code, :body) do
    def [](_k) = nil
  end

  ANSWER = JSON.generate(
    "lists" => [{ "id" => "l1", "contactCount" => 3 }], "segments" => [], "topics" => [],
    "broadcasts" => [{ "id" => "b1" }], "runs" => [{ "id" => "run1" }], "templates" => [],
    "template" => { "id" => "tp1", "slug" => "welcome" }, "versions" => [{ "id" => "v1" }],
    "version" => { "id" => "v1", "body" => "<p/>" },
    "data" => [{ "id" => "x1" }], "has_more" => true, "purchase" => { "orderId" => "1001" }, "duplicate" => false,
    "offer" => { "id" => "of_1" }, "code" => { "code" => "XMAS-7KQ2MP4D", "valid" => true }
  )

  class Recorder
    attr_reader :seen

    def initialize
      @seen = []
    end

    def use_ssl=(_); end
    def open_timeout=(_); end
    def read_timeout=(_); end

    def request(req)
      @seen << { line: "#{req.method} #{req.path}", body: req.body && JSON.parse(req.body), idem: req["Idempotency-Key"] }
      Resp.new("200", ANSWER)
    end
  end

  def recording
    rec = Recorder.new
    original = Net::HTTP.method(:new)
    Net::HTTP.define_singleton_method(:new) { |*_| rec }
    yield Quolle::Client.new(api_key: "qle_test", max_retries: 0), rec
  ensure
    Net::HTTP.define_singleton_method(:new, original)
  end

  def lines(rec) = rec.seen.map { |s| s[:line] }

  def test_contacts_and_lists
    recording do |q, rec|
      assert_equal 3, q.contacts.lists.list.first["contactCount"]
      q.contacts.lists.create("Newsletter")
      q.contacts.lists.update("l1", double_opt_in: true, double_opt_in_redirect: nil)
      q.contacts.lists.signup_form("l1")
      q.contacts.lists.set_signup_form("l1", enabled: true, origins: ["https://acme.com"])
      q.contacts.lists.remove("l1")
      q.contacts.list("l1", page: 2, limit: 50)
      q.contacts.create("l1", email: "a@acme.com", first_name: "Ada", metadata: { plan: "pro" })
      q.contacts.remove("l1", "c1")
      q.contacts.resend_confirmation("l1", "c1")
      assert_equal [
        "GET /v1/contacts/lists",
        "POST /v1/contacts/lists",
        "PATCH /v1/contacts/lists/l1",
        "GET /v1/contacts/lists/l1/signup-form",
        "PUT /v1/contacts/lists/l1/signup-form",
        "DELETE /v1/contacts/lists/l1",
        "GET /v1/contacts/l1?page=2&limit=50",
        "POST /v1/contacts/l1",
        "DELETE /v1/contacts/l1/c1",
        "POST /v1/contacts/l1/c1/resend-confirmation"
      ], lines(rec)
      assert_equal({ "name" => "Newsletter" }, rec.seen[1][:body])
      # An explicit nil is sent as null ("clear it"); arguments not passed are left out.
      assert_equal({ "doubleOptIn" => true, "doubleOptInRedirect" => nil }, rec.seen[2][:body])
      assert_equal({ "enabled" => true, "origins" => ["https://acme.com"] }, rec.seen[4][:body])
      assert_equal({ "email" => "a@acme.com", "firstName" => "Ada", "metadata" => { "plan" => "pro" } }, rec.seen[7][:body])
    end
  end

  def test_segments_topics_suppressions_blocklist
    recording do |q, rec|
      rule = { "all" => [{ "field" => "metadata.plan", "op" => "eq", "value" => "pro" }] }
      q.segments.list
      q.segments.create("Pro", rule)
      q.segments.update("s1", "Pro users", rule)
      q.segments.fields
      q.segments.preview(rule)
      q.segments.contacts("s1", limit: 10)
      q.segments.remove("s1")
      q.topics.list(include_archived: true)
      q.topics.create("Offers")
      q.topics.update("t1", archived: true)
      q.topics.opt_outs("t1")
      q.topics.remove("t1")
      q.suppressions.list(reason: "bounce", limit: 20)
      q.suppressions.create("x@acme.com")
      q.suppressions.remove("x+tag@acme.com")
      q.blocklist.list
      q.blocklist.create("spamtrap.example")
      q.blocklist.remove("b1")
      assert_equal [
        "GET /v1/segments",
        "POST /v1/segments",
        "PUT /v1/segments/s1",
        "GET /v1/segments/fields",
        "POST /v1/segments/preview",
        "GET /v1/segments/s1/contacts?limit=10",
        "DELETE /v1/segments/s1",
        "GET /v1/topics?includeArchived=true",
        "POST /v1/topics",
        "PATCH /v1/topics/t1",
        "GET /v1/topics/t1/opt-outs",
        "DELETE /v1/topics/t1",
        "GET /v1/suppressions?reason=bounce&limit=20",
        "POST /v1/suppressions",
        "DELETE /v1/suppressions/x%2Btag%40acme.com",
        "GET /v1/blocklist",
        "POST /v1/blocklist",
        "DELETE /v1/blocklist/b1"
      ], lines(rec)
      assert_equal({ "name" => "Pro", "rule" => rule }, rec.seen[1][:body])
      assert_equal({ "rule" => rule }, rec.seen[4][:body])
      assert_equal({ "archived" => true }, rec.seen[9][:body])
      assert_equal({ "pattern" => "spamtrap.example" }, rec.seen[16][:body])
    end
  end

  def test_campaigns
    recording do |q, rec|
      draft = { list_id: "l1", from: "Acme <news@mail.acme.com>", subject: "Hi", html: "<p>Hi</p>" }
      assert_equal "b1", q.campaigns.list.first["id"]
      q.campaigns.create(**draft, segment_id: "s1", scheduled_at: "2027-01-05T09:00:00Z", idempotency_key: "launch-1")
      q.campaigns.get("b1")
      q.campaigns.cancel("b1")
      q.campaigns.preflight(**draft)
      q.campaigns.preview("l1", topic_id: nil)
      q.campaigns.test(to: "me@acme.com", **draft)
      q.campaigns.recipients("b1", filter: "not_opened", limit: 200)
      q.campaigns.recipient("b1", "r1")
      q.campaigns.send_time_insights(days: 30, tz: "Africa/Lagos")
      q.campaigns.plan_usage
      assert_equal [
        "GET /v1/broadcasts",
        "POST /v1/broadcasts",
        "GET /v1/broadcasts/b1",
        "POST /v1/broadcasts/b1/cancel",
        "POST /v1/broadcasts/preflight",
        "POST /v1/broadcasts/preview",
        "POST /v1/broadcasts/test",
        "GET /v1/broadcasts/b1/recipients?filter=not_opened&limit=200",
        "GET /v1/broadcasts/b1/recipients/r1",
        "GET /v1/broadcasts/insights/send-time?days=30&tz=Africa%2FLagos",
        "GET /v1/broadcasts/plan/usage"
      ], lines(rec)
      assert_equal({ "listId" => "l1", "from" => "Acme <news@mail.acme.com>", "subject" => "Hi", "html" => "<p>Hi</p>",
                     "segmentId" => "s1", "scheduledAt" => "2027-01-05T09:00:00Z" }, rec.seen[1][:body])
      assert_equal "launch-1", rec.seen[1][:idem]
      assert_nil rec.seen[4][:idem]
      assert_equal({ "listId" => "l1", "topicId" => nil }, rec.seen[5][:body])
      assert_equal "me@acme.com", rec.seen[6][:body]["to"]
    end
  end

  def test_automations
    recording do |q, rec|
      steps = [
        { key: "t", type: "trigger", config: { on: "list", listId: "l1" } },
        { key: "e", type: "send_email", config: { template: "welcome", from: "a@mail.acme.com" } }
      ]
      connections = [{ from: "t", to: "e" }]
      q.automations.list
      q.automations.create(name: "Welcome", steps: steps, connections: connections)
      q.automations.get("a1")
      q.automations.update("a1", name: "Welcome v2", topic_id: nil)
      q.automations.enable("a1")
      q.automations.disable("a1")
      q.automations.duplicate("a1")
      assert_equal "run1", q.automations.runs("a1", status: "running").first["id"]
      q.automations.stats("a1")
      q.automations.test("a1", email: "me@acme.com", send_to_me: true)
      q.automations.cancel_run("run1")
      q.automations.archive("a1")
      assert_equal [
        "GET /v1/automations",
        "POST /v1/automations",
        "GET /v1/automations/a1",
        "PATCH /v1/automations/a1",
        "POST /v1/automations/a1/enable",
        "POST /v1/automations/a1/disable",
        "POST /v1/automations/a1/duplicate",
        "GET /v1/automations/a1/runs?status=running",
        "GET /v1/automations/a1/stats",
        "POST /v1/automations/a1/test",
        "POST /v1/automations/runs/run1/cancel",
        "POST /v1/automations/a1/archive"
      ], lines(rec)
      assert_equal JSON.parse(JSON.generate(name: "Welcome", steps: steps, connections: connections)), rec.seen[1][:body]
      assert_equal({ "name" => "Welcome v2", "topicId" => nil }, rec.seen[3][:body])
      assert_equal({ "email" => "me@acme.com", "sendToMe" => true }, rec.seen[9][:body])
      assert_includes Quolle::Resources::Automations::STEP_TYPES, "send_email"
    end
  end

  def test_templates
    recording do |q, rec|
      q.templates.list
      assert_equal "welcome", q.templates.create(slug: "welcome", name: "Welcome", subject: "Hi {{name}}", body: "<p>Hi</p>")["slug"]
      assert_equal "tp1", q.templates.get("tp1")["id"]
      q.templates.update("tp1", text_body: nil, layout: nil)
      assert_equal "v1", q.templates.versions("tp1").first["id"]
      assert_equal "<p/>", q.templates.version("tp1", "v1")["body"]
      q.templates.stats("tp1", from: "2026-12-01")
      q.templates.timeseries("tp1")
      q.templates.remove("tp1")
      assert_equal [
        "GET /v1/templates",
        "POST /v1/templates",
        "GET /v1/templates/tp1",
        "PUT /v1/templates/tp1",
        "GET /v1/templates/tp1/versions",
        "GET /v1/templates/tp1/versions/v1",
        "GET /v1/templates/tp1/stats?from=2026-12-01",
        "GET /v1/templates/tp1/stats/timeseries",
        "DELETE /v1/templates/tp1"
      ], lines(rec)
      assert_equal({ "slug" => "welcome", "name" => "Welcome", "subject" => "Hi {{name}}", "body" => "<p>Hi</p>" }, rec.seen[1][:body])
      assert_equal({ "textBody" => nil, "layout" => nil }, rec.seen[3][:body])
    end
  end

  def test_domain_tracking
    recording do |q, rec|
      q.domains.status("d1")
      q.domains.set_tracking("d1", false)
      q.domains.set_tracking_domain("d1", "links.acme.com")
      q.domains.verify_tracking_domain("d1")
      q.domains.remove_tracking_domain("d1")
      q.domains.share_records("d1", email: "it@acme.com")
      assert_equal [
        "GET /v1/domains/d1/status",
        "PATCH /v1/domains/d1/tracking",
        "PUT /v1/domains/d1/tracking-domain",
        "POST /v1/domains/d1/tracking-domain/verify",
        "DELETE /v1/domains/d1/tracking-domain",
        "POST /v1/domains/d1/share-records"
      ], lines(rec)
      assert_equal({ "enabled" => false }, rec.seen[1][:body])
      assert_equal({ "trackingDomain" => "links.acme.com" }, rec.seen[2][:body])
      assert_equal({ "email" => "it@acme.com" }, rec.seen[5][:body])
    end
  end

  # ── On the wire: a real socket ────────────────────────────────────────────

  # A one-request HTTP server. Answers with +reply+ ([status, content_type, body])
  # and yields what arrived.
  def serve(reply)
    server = TCPServer.new("127.0.0.1", 0)
    port = server.addr[1]
    got = {}
    thread = Thread.new do
      sock = server.accept
      got[:request_line] = sock.gets.to_s.strip
      headers = {}
      while (line = sock.gets) && line != "\r\n"
        k, v = line.split(":", 2)
        headers[k.downcase] = v.strip
      end
      got[:headers] = headers
      got[:body] = sock.read(headers["content-length"].to_i)
      status, type, body = reply
      sock.write("HTTP/1.1 #{status} X\r\nContent-Type: #{type}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
      sock.close
    end
    client = Quolle::Client.new(api_key: "qle_test", base_url: "http://127.0.0.1:#{port}", max_retries: 0)
    yield client, got, thread
  ensure
    server&.close
  end

  def test_import_sends_multipart_from_a_file
    csv = "email,first_name\na@acme.com,Ada\nb@acme.com,Bo\n"
    Dir.mktmpdir do |dir|
      path = File.join(dir, "customers.csv")
      File.write(path, csv)
      serve([200, "application/json", JSON.generate(imported: 2, message: "Imported 2 contacts")]) do |q, got, thread|
        result = q.contacts.import("l1", file: path, consent: "customers", typos: "fix")
        thread.join
        assert_equal 2, result["imported"]
        assert_equal "POST /v1/contacts/l1/import HTTP/1.1", got[:request_line]
        assert_equal "Bearer qle_test", got[:headers]["authorization"]
        boundary = got[:headers]["content-type"][/\Amultipart\/form-data; boundary=(.+)\z/, 1]
        refute_nil boundary
        body = got[:body]
        assert_includes body, %(name="file"; filename="customers.csv"\r\nContent-Type: text/csv\r\n\r\n#{csv}\r\n)
        assert_includes body, %(name="consent"\r\n\r\ncustomers\r\n)
        assert_includes body, %(name="typos"\r\n\r\nfix\r\n)
        assert body.end_with?("--#{boundary}--\r\n")
      end
    end
  end

  def test_import_from_contents_surfaces_consent_required
    serve([400, "application/json", JSON.generate(code: "consent_required", error: "Tell us how they agreed")]) do |q, got, thread|
      err = assert_raises(Quolle::Error) { q.contacts.import("l1", csv: "email\na@acme.com\n", consent: "customers") }
      thread.join
      assert_equal "consent_required", err.code
      assert_equal 400, err.status_code
      assert_includes got[:body], %(filename="contacts.csv")
      refute_includes got[:body], %(name="typos")
    end
  end

  def test_import_needs_a_file
    assert_raises(ArgumentError) { Quolle::Client.new(api_key: "qle_test").contacts.import("l1", consent: "customers") }
  end

  def test_export_recipients_returns_csv_text
    serve([200, "text/csv; charset=utf-8", "email,status\na@acme.com,delivered\n"]) do |q, got, thread|
      assert_equal "email,status\na@acme.com,delivered\n", q.campaigns.export_recipients("b1", filter: "not_opened")
      thread.join
      assert_equal "GET /v1/broadcasts/b1/recipients/export?filter=not_opened HTTP/1.1", got[:request_line]
    end
  end

  # ── Held campaigns, links, the report and templates ──────────────────────

  def test_resume_links_and_from_template_routes
    recording do |q, rec|
      q.campaigns.resume("b1")
      q.campaigns.links("b1")
      q.campaigns.from_template("tpl 1")
      q.campaigns.create(list_id: "l1", from: "news@mail.acme.com", subject: "Hi", html: "<p>Hi</p>", template_id: "tpl_1")
      assert_equal [
        "POST /v1/broadcasts/b1/resume",
        "GET /v1/broadcasts/b1/links",
        "GET /v1/broadcasts/from-template/tpl%201",
        "POST /v1/broadcasts",
      ], lines(rec)
      assert_equal "tpl_1", rec.seen[3][:body]["templateId"]
    end
  end

  def test_report_returns_the_file_bytes_untouched
    pdf = "%PDF-1.7\n\x00\xff\x10 binary".b
    serve([200, "application/pdf", pdf]) do |q, got, thread|
      bytes = q.campaigns.report("b1", format: "xlsx", tz: "Europe/London")
      thread.join
      assert_equal pdf, bytes
      assert_equal Encoding::BINARY, bytes.encoding
      assert_equal "GET /v1/broadcasts/b1/report?format=xlsx&tz=Europe%2FLondon HTTP/1.1", got[:request_line]
      assert_equal "*/*", got[:headers]["accept"]
    end
  end

  def test_a_refused_resume_says_why
    serve([402, "application/json", JSON.generate(code: "subscription_past_due", error: "Pay first")]) do |q, _got, thread|
      err = assert_raises(Quolle::Error) { q.campaigns.resume("b1") }
      thread.join
      assert_equal "subscription_past_due", err.code
      assert_equal 402, err.status_code
    end
  end

  def test_call_reaches_any_route
    serve([200, "application/json", JSON.generate(plan: "growth")]) do |q, got, thread|
      assert_equal "growth", q.call("GET", "/v1/usage")["plan"]
      thread.join
      assert_equal "GET /v1/usage HTTP/1.1", got[:request_line]
    end
  end

  def test_email_additions
    recording do |q, rec|
      q.emails.create(from: "a@acme.com", to: "b@x.com", subject: "Hi", html: "<p>Hi</p>",
                      cc: ["c@x.com"], bcc: "d@x.com", reply_to: %w[r1@acme.com r2@acme.com],
                      headers: { "X-Ref" => "1" }, topic_id: "t1")
      q.emails.reschedule("e1", Time.utc(2027, 1, 2, 3, 4, 5))
      q.emails.attachments("e1")
      q.emails.share("e1", expires_in_hours: 4)
      q.emails.share("e1")
      assert_equal ["POST /v1/emails/send", "PATCH /v1/emails/e1", "GET /v1/emails/e1/attachments",
                    "POST /v1/emails/e1/share", "POST /v1/emails/e1/share"], lines(rec)
      sent = rec.seen[0][:body]
      assert_equal ["c@x.com"], sent["cc"]
      assert_equal "d@x.com", sent["bcc"]
      assert_equal %w[r1@acme.com r2@acme.com], sent["replyTo"]
      assert_equal({ "X-Ref" => "1" }, sent["headers"])
      assert_equal "t1", sent["topicId"]
      assert_equal({ "scheduledAt" => "2027-01-02T03:04:05Z" }, rec.seen[1][:body])
      assert_equal({ "expiresInHours" => 4 }, rec.seen[3][:body])
      assert_equal({}, rec.seen[4][:body])
    end
  end

  def test_keys_templates_suppressions_domains_additions
    recording do |q, rec|
      q.api_keys.rename("k1", "Staging")
      assert_equal "tp1", q.templates.publish("tp1")["id"]
      q.templates.duplicate("tp1", slug: "welcome-v2")
      q.suppressions.create_many(%w[a@x.com b@x.com])
      q.suppressions.remove_many(["a@x.com"])
      q.domains.records("d1")
      q.domains.records("d1", check: true)
      assert_equal ["PATCH /v1/keys/k1", "POST /v1/templates/tp1/publish", "POST /v1/templates/tp1/duplicate",
                    "POST /v1/suppressions/batch", "POST /v1/suppressions/batch/remove",
                    "GET /v1/domains/d1/records", "GET /v1/domains/d1/records?check=true"], lines(rec)
      assert_equal({ "name" => "Staging" }, rec.seen[0][:body])
      assert_equal({ "slug" => "welcome-v2" }, rec.seen[2][:body])
      assert_equal({ "emails" => %w[a@x.com b@x.com] }, rec.seen[3][:body])
    end
  end

  def test_campaign_drafts_and_paging
    recording do |q, rec|
      assert_equal [{ "id" => "b1" }], q.campaigns.list(limit: 10, after: "b0")
      q.campaigns.create_draft(name: "Feb", list_id: "l1", idempotency_key: "k-1")
      q.campaigns.update_draft("b1", subject: "Hello", segment_id: nil)
      q.campaigns.duplicate("b1")
      q.campaigns.send_draft("b1", scheduled_at: "2027-01-02T09:00:00Z", idempotency_key: "k-2")
      q.campaigns.send_draft("b1")
      q.campaigns.delete_draft("b1")
      assert_equal ["GET /v1/broadcasts?limit=10&after=b0", "POST /v1/broadcasts/drafts", "PATCH /v1/broadcasts/b1",
                    "POST /v1/broadcasts/b1/duplicate", "POST /v1/broadcasts/b1/send", "POST /v1/broadcasts/b1/send",
                    "DELETE /v1/broadcasts/b1"], lines(rec)
      assert_equal({ "name" => "Feb", "listId" => "l1" }, rec.seen[1][:body])
      assert_equal "k-1", rec.seen[1][:idem]
      assert_equal({ "subject" => "Hello", "segmentId" => nil }, rec.seen[2][:body])
      assert_equal({ "scheduledAt" => "2027-01-02T09:00:00Z" }, rec.seen[4][:body])
      assert_equal "k-2", rec.seen[4][:idem]
      assert_equal({}, rec.seen[5][:body])
    end
  end

  def test_account_contacts_properties_imports_request_logs
    recording do |q, rec|
      q.contacts.list_all(email: "ada", unsubscribed: false, limit: 50)
      q.contacts.retrieve("ada@x.com")
      q.contacts.add(email: "ada@x.com", list_ids: %w[l1 l2])
      q.contacts.update("c1", metadata: { plan: nil }, unsubscribed: true, phone: nil)
      q.contacts.add_to_list("c1", "l1")
      q.contacts.remove_from_list("c1", "l1")
      q.contacts.segments("c1")
      q.contacts.delete("c1")
      q.contacts.list("l1", after: "c9", limit: 20)
      q.contacts.properties.list
      q.contacts.properties.create(key: "plan", type: "string")
      q.contacts.properties.update("p1", description: "Billing plan")
      q.contacts.properties.remove("p1")
      q.contacts.imports.list(limit: 5)
      q.contacts.imports.get("i1")
      q.request_logs.list(status: "4xx", method: "POST", api_key_id: "k1")
      q.request_logs.get("req1")
      assert_equal [
        "GET /v1/contacts?email=ada&unsubscribed=false&limit=50",
        "GET /v1/contacts/ada%40x.com",
        "POST /v1/contacts",
        "PATCH /v1/contacts/c1",
        "POST /v1/contacts/c1/lists/l1",
        "DELETE /v1/contacts/c1/lists/l1",
        "GET /v1/contacts/c1/segments",
        "DELETE /v1/contacts/c1",
        "GET /v1/contacts/l1?limit=20&after=c9",
        "GET /v1/contacts/properties",
        "POST /v1/contacts/properties",
        "PATCH /v1/contacts/properties/p1",
        "DELETE /v1/contacts/properties/p1",
        "GET /v1/contacts/imports?limit=5",
        "GET /v1/contacts/imports/i1",
        "GET /v1/request-logs?status=4xx&method=POST&apiKeyId=k1",
        "GET /v1/request-logs/req1"
      ], lines(rec)
      assert_equal({ "email" => "ada@x.com", "listIds" => %w[l1 l2] }, rec.seen[2][:body])
      assert_equal({ "phone" => nil, "metadata" => { "plan" => nil }, "unsubscribed" => true }, rec.seen[3][:body])
      assert_equal({ "description" => "Billing plan" }, rec.seen[11][:body])
    end
  end

  def test_purchases
    recording do |q, rec|
      r = q.purchases.report(order_id: "1001", amount: 15_000, email: "ada@acme.com", currency: "NGN", code: "XMAS-7KQ2MP4D")
      assert_equal false, r["duplicate"]
      page = q.purchases.list(campaign_id: "bc_1", limit: 10)
      assert_equal({ "data" => [{ "id" => "x1" }], "has_more" => true }, page)
      assert_equal "1001", q.purchases.get("order #7")["orderId"]
      q.purchases.refund("1001")
      assert_equal [
        "POST /v1/purchases",
        "GET /v1/purchases?campaignId=bc_1&limit=10",
        "GET /v1/purchases/order%20%237",
        "POST /v1/purchases/1001/refund"
      ], lines(rec)
      assert_equal({ "orderId" => "1001", "amount" => 15_000, "email" => "ada@acme.com", "currency" => "NGN",
                     "code" => "XMAS-7KQ2MP4D" }, rec.seen[0][:body])
    end
  end

  def test_offers
    recording do |q, rec|
      q.offers.create(name: "Xmas", kind: "generated", prefix: "XMAS")
      assert_equal "x1", q.offers.list(include_archived: true)[0]["id"]
      assert_equal "of_1", q.offers.get("of_1")["id"]
      q.offers.update("of_1", archived: true, expires_at: nil)
      q.offers.upload_codes("of_1", %w[A1B2C3 D4E5F6])
      assert q.offers.list_codes("of_1", status: "available", limit: 100)["has_more"]
      assert q.offers.check_code(" xmas-7kq2mp4d ")["valid"]
      q.offers.redeem_code("XMAS-7KQ2MP4D", order_id: "1001")
      q.campaigns.create(list_id: "l1", from: "a@acme.com", subject: "Gift", html: "{{offerCode}}", offer_id: "of_1")
      q.campaigns.create_draft(offer_id: "of_1")
      q.campaigns.update_draft("bc_1", offer_id: nil)
      assert_equal [
        "POST /v1/offers",
        "GET /v1/offers?includeArchived=true",
        "GET /v1/offers/of_1",
        "PATCH /v1/offers/of_1",
        "POST /v1/offers/of_1/codes",
        "GET /v1/offers/of_1/codes?status=available&limit=100",
        "GET /v1/offers/codes/xmas-7kq2mp4d",
        "POST /v1/offers/codes/XMAS-7KQ2MP4D/redeem",
        "POST /v1/broadcasts",
        "POST /v1/broadcasts/drafts",
        "PATCH /v1/broadcasts/bc_1"
      ], lines(rec)
      assert_equal({ "name" => "Xmas", "kind" => "generated", "prefix" => "XMAS" }, rec.seen[0][:body])
      assert_equal({ "archived" => true, "expiresAt" => nil }, rec.seen[3][:body])
      assert_equal({ "codes" => %w[A1B2C3 D4E5F6] }, rec.seen[4][:body])
      assert_equal({ "orderId" => "1001" }, rec.seen[7][:body])
      assert_equal "of_1", rec.seen[8][:body]["offerId"]
      assert_equal({ "offerId" => "of_1" }, rec.seen[9][:body])
      assert_equal({ "offerId" => nil }, rec.seen[10][:body])
    end
  end
end
