# frozen_string_literal: true

require_relative "path"
require_relative "body"

module Quolle
  module Resources
    # Marketing campaigns to a contact list (+client.campaigns+); the API's
    # /v1/broadcasts routes. They need a marketing plan and an approved
    # account. Unsubscribed, bounced and complained addresses, and topic
    # opt-outs, are left out automatically. Needs a full-access API key.
    class Campaigns
      include Body

      def initialize(client)
        @client = client
      end

      # @return [Array<Hash>] campaigns, newest first, with delivery and
      #   engagement counts (50 by default; #list_page also gives +has_more+)
      def list(limit: nil, after: nil, before: nil)
        list_page(limit: limit, after: after, before: before)["broadcasts"] || []
      end

      # One page: +broadcasts+ and +has_more+. +limit:+ up to 100; pass the last
      # id as +after:+ for the next page.
      def list_page(limit: nil, after: nil, before: nil)
        @client.call("GET", "/v1/broadcasts", query: { limit: limit, after: after, before: before })
      end

      # Save a campaign without sending it. Every field is optional; send it
      # later with #send_draft. +get(id)["draft"]+ reads it back.
      def create_draft(name: UNSET, list_id: UNSET, from: nil, reply_to: UNSET, subject: nil, html: nil,
                       topic_id: UNSET, segment_id: UNSET, template_id: UNSET, offer_id: UNSET, idempotency_key: nil)
        body = draft_fields(name, list_id, from, reply_to, subject, html, topic_id, segment_id, template_id, offer_id)
        headers = idempotency_key ? { "Idempotency-Key" => idempotency_key } : {}
        @client.request("POST", "/v1/broadcasts/drafts", body: body, headers: headers)["draft"]
      end

      # Change a draft: only the fields passed; +nil+ clears one. 409 once it
      # isn't a draft.
      def update_draft(id, name: UNSET, list_id: UNSET, from: nil, reply_to: UNSET, subject: nil, html: nil,
                       topic_id: UNSET, segment_id: UNSET, template_id: UNSET, offer_id: UNSET)
        body = draft_fields(name, list_id, from, reply_to, subject, html, topic_id, segment_id, template_id, offer_id)
        @client.request("PATCH", "/v1/broadcasts/#{Path.escape(id)}", body: body)["draft"]
      end

      # Copy any campaign, sent or not, into a new draft.
      def duplicate(id)
        @client.request("POST", "/v1/broadcasts/#{Path.escape(id)}/duplicate")["draft"]
      end

      # Delete a draft. A campaign that was scheduled or sent keeps its history
      # (409); cancel it instead.
      def delete_draft(id)
        @client.request("DELETE", "/v1/broadcasts/#{Path.escape(id)}")
      end

      # Send a draft now, or at +scheduled_at:+. Same checks as #create; an
      # incomplete draft gets 400 naming the missing +fields+ and stays a draft.
      def send_draft(id, scheduled_at: nil, idempotency_key: nil)
        headers = idempotency_key ? { "Idempotency-Key" => idempotency_key } : {}
        @client.request("POST", "/v1/broadcasts/#{Path.escape(id)}/send",
                        body: Body.compact(scheduledAt: scheduled_at), headers: headers)
      end

      # Send a campaign now, or at +scheduled_at:+ (ISO 8601). +topic_id:+
      # leaves out people who opted out of that topic; +segment_id:+ sends only
      # to the list's contacts matching that segment. +template_id:+ records the
      # saved template it started from (see #from_template); the +html:+ passed
      # is what's sent. +offer_id:+ gives each recipient their own coupon code
      # from that offer, shown where the message has +{{offerCode}}+. Pass
      # +idempotency_key:+ so a retried call can't send it twice.
      def create(list_id:, from:, subject:, html:, name: nil, reply_to: nil, topic_id: UNSET, segment_id: UNSET,
                 scheduled_at: nil, template_id: nil, offer_id: nil, idempotency_key: nil)
        body = message(list_id, from, subject, html, name, reply_to, topic_id, segment_id)
        body[:scheduledAt] = scheduled_at if scheduled_at
        body[:templateId] = template_id if template_id
        body[:offerId] = offer_id if offer_id
        headers = idempotency_key ? { "Idempotency-Key" => idempotency_key } : {}
        @client.request("POST", "/v1/broadcasts", body: body, headers: headers)
      end

      # One campaign with its +stats+, +dispatch+ and per-recipient activity.
      # +hold+ (also on #list) says why a campaign is held, or why a due
      # scheduled one is waiting: +{"code", "message", "resumable"}+, else nil.
      # +sourceTemplate+ is the saved template it started from, if any.
      # +offer+ is its coupon offer and +revenue+ what it earned (+purchases+,
      # +buyers+, +revenue+ per currency, +conversionRate+, ...).
      # @return [Hash]
      def get(id)
        @client.request("GET", "/v1/broadcasts/#{Path.escape(id)}")
      end

      # Cancel a draft, scheduled, sending or held campaign. +stopped+ is how many won't be mailed.
      def cancel(id)
        @client.request("POST", "/v1/broadcasts/#{Path.escape(id)}/cancel")
      end

      # Send the rest of a campaign your account stopped part-way
      # (+hold["resumable"]+): once the marketing plan is paid or upgraded, or
      # the sending domain verifies again. The plan, limits and domain are
      # checked again for everyone still waiting; if one still stands this
      # raises Quolle::Error with that +code+ (e.g. "subscription_past_due"). A
      # campaign Quolle held raises a 403: contact support, or cancel it.
      # @return [Hash] +message+, +remaining+
      def resume(id)
        @client.request("POST", "/v1/broadcasts/#{Path.escape(id)}/resume")
      end

      # Which links readers clicked, most clicked first.
      # @return [Hash] +links+, +people+, +clicks+, +since+
      def links(id)
        @client.request("GET", "/v1/broadcasts/#{Path.escape(id)}/links")
      end

      # The campaign report as file bytes: a PDF, or an Excel workbook
      # (+format: "xlsx"+) that adds every recipient (up to 50,000). Times in
      # +tz:+ (IANA, default Africa/Lagos). Limited to 30 reports an hour per account.
      #
      #   File.binwrite("report.pdf", quolle.campaigns.report(id))
      # @return [String] binary
      def report(id, format: "pdf", tz: nil)
        @client.call("GET", "/v1/broadcasts/#{Path.escape(id)}/report", query: { format: format, tz: tz }, response: :bytes)
      end

      # A saved template's subject and HTML (layout included), to start a
      # campaign from. +unknownFields+ lists merge tags no contact has. Pass
      # +template_id:+ to #create to record where it came from.
      # @return [Hash]
      def from_template(template_id)
        @client.request("GET", "/v1/broadcasts/from-template/#{Path.escape(template_id)}")
      end

      # Check a campaign before sending: +ok+, and +issues+ such as an
      # unverified From domain or an unknown merge tag.
      def preflight(list_id:, from:, subject:, html:, topic_id: UNSET, segment_id: UNSET)
        @client.request("POST", "/v1/broadcasts/preflight",
                        body: message(list_id, from, subject, html, nil, nil, topic_id, segment_id))
      end

      # How many people a campaign would actually reach (+recipientCount+, +sample+).
      def preview(list_id, topic_id: UNSET, segment_id: UNSET)
        body = { listId: list_id }.merge(Body.nullable(topicId: topic_id, segmentId: segment_id))
        @client.request("POST", "/v1/broadcasts/preview", body: body)
      end

      # Send one test copy to +to:+ (an address on your account or team).
      def test(to:, list_id:, from:, subject:, html:, name: nil, reply_to: nil, topic_id: UNSET, segment_id: UNSET)
        body = { to: to }.merge(message(list_id, from, subject, html, name, reply_to, topic_id, segment_id))
        @client.request("POST", "/v1/broadcasts/test", body: body)
      end

      # A campaign's +recipients+, filtered (all, delivered, opened, not_opened,
      # clicked, bounced, unsubscribed, skipped) and paged (100 by default, at most 500).
      def recipients(id, filter: nil, q: nil, cursor: nil, limit: nil)
        @client.call("GET", "/v1/broadcasts/#{Path.escape(id)}/recipients",
                     query: { filter: filter, q: q, cursor: cursor, limit: limit })
      end

      # @return [Hash] one recipient's activity on a campaign
      def recipient(id, recipient_id)
        @client.request("GET", "/v1/broadcasts/#{Path.escape(id)}/recipients/#{Path.escape(recipient_id)}")
      end

      # @return [String] a campaign's recipients as CSV, e.g. +filter: "not_opened"+ for a resend list
      def export_recipients(id, filter: nil)
        @client.call("GET", "/v1/broadcasts/#{Path.escape(id)}/recipients/export", query: { filter: filter }, response: :text)
      end

      # When your marketing mail gets opened, by day and hour, to choose a send time.
      def send_time_insights(campaign_id: nil, days: nil, tz: nil)
        @client.call("GET", "/v1/broadcasts/insights/send-time", query: { campaignId: campaign_id, days: days, tz: tz })
      end

      # @return [Hash] marketing plan, contact and monthly send usage
      def plan_usage
        @client.request("GET", "/v1/broadcasts/plan/usage")
      end

      private

      def draft_fields(name, list_id, from, reply_to, subject, html, topic_id, segment_id, template_id, offer_id = UNSET)
        Body.compact(from: from, subject: subject, html: html)
            .merge(Body.nullable(name: name, listId: list_id, replyTo: reply_to, topicId: topic_id,
                                 segmentId: segment_id, templateId: template_id, offerId: offer_id))
      end

      def message(list_id, from, subject, html, name, reply_to, topic_id, segment_id)
        Body.compact(listId: list_id, from: from, subject: subject, html: html, name: name, replyTo: reply_to)
            .merge(Body.nullable(topicId: topic_id, segmentId: segment_id))
      end
    end
  end
end
