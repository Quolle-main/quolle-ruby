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

      # @return [Array<Hash>] campaigns, newest first, with delivery and engagement counts
      def list
        @client.request("GET", "/v1/broadcasts")["broadcasts"] || []
      end

      # Send a campaign now, or at +scheduled_at:+ (ISO 8601). +topic_id:+
      # leaves out people who opted out of that topic; +segment_id:+ sends only
      # to the list's contacts matching that segment. Pass +idempotency_key:+
      # so a retried call can't send it twice.
      def create(list_id:, from:, subject:, html:, name: nil, reply_to: nil, topic_id: UNSET, segment_id: UNSET,
                 scheduled_at: nil, idempotency_key: nil)
        body = message(list_id, from, subject, html, name, reply_to, topic_id, segment_id)
        body[:scheduledAt] = scheduled_at if scheduled_at
        headers = idempotency_key ? { "Idempotency-Key" => idempotency_key } : {}
        @client.request("POST", "/v1/broadcasts", body: body, headers: headers)
      end

      # @return [Hash] one campaign with its +stats+, +dispatch+ and per-recipient activity
      def get(id)
        @client.request("GET", "/v1/broadcasts/#{Path.escape(id)}")
      end

      # Cancel a draft, scheduled or sending campaign. +stopped+ is how many won't be mailed.
      def cancel(id)
        @client.request("POST", "/v1/broadcasts/#{Path.escape(id)}/cancel")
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

      def message(list_id, from, subject, html, name, reply_to, topic_id, segment_id)
        Body.compact(listId: list_id, from: from, subject: subject, html: html, name: name, replyTo: reply_to)
            .merge(Body.nullable(topicId: topic_id, segmentId: segment_id))
      end
    end
  end
end
