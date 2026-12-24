# frozen_string_literal: true

require "time"

module Quolle
  module Resources
    # Send and manage emails.
    class Emails
      def initialize(client)
        @client = client
      end

      # Queue an email for immediate or scheduled delivery.
      #
      # Provide either +:html+ (with +:subject+) or a +:template+ slug (with
      # optional +:variables+). Pass +idempotency_key:+ to make retries safe.
      # +type:+ (or +message_type:+) is "transactional" (default) or
      # "marketing"; marketing mail gets unsubscribe headers and honours
      # unsubscribes.
      #
      # +cc:+ and +bcc:+ take an address or an array; +to+, +cc+ and +bcc+
      # together take at most 50 (not on send_batch). +reply_to:+ takes one
      # address or up to 10. +headers:+ adds up to 12 of your own email
      # headers. +topic_id:+ skips contacts who opted out of that topic.
      #
      # @param params [Hash] from:, to:, cc:, bcc:, subject:, html:, text:,
      #   template:, variables:, reply_to:/replyTo:, headers:, topic_id:/topicId:,
      #   scheduled_at:/scheduledAt:, metadata:, attachments:, type:
      # @return [Hash] at least "id" and "message"
      def create(idempotency_key: nil, **params)
        headers = idempotency_key ? { "Idempotency-Key" => idempotency_key } : {}
        @client.request("POST", "/v1/emails/send", body: normalize(params), headers: headers)
      end

      # Same as {#create}. Kept because it's the documented name; note that it
      # shadows Object#send on this object, so prefer +create+ in new code
      # (and +public_send+ / +__send__+ for dynamic dispatch).
      def send(idempotency_key: nil, **params)
        create(idempotency_key: idempotency_key, **params)
      end

      # Send up to 100 emails in one all-or-nothing request.
      #
      # @param emails [Array<Hash>]
      # @return [Hash] { "queued" => Integer, "ids" => Array<String> }
      def send_batch(emails, idempotency_key: nil)
        headers = idempotency_key ? { "Idempotency-Key" => idempotency_key } : {}
        body = { emails: emails.map { |e| normalize(e) } }
        @client.request("POST", "/v1/emails/batch", body: body, headers: headers)
      end

      # Retrieve a single email by ID.
      # @return [Hash]
      def get(id)
        resp = @client.request("GET", "/v1/emails/#{escape(id)}")
        resp["email"] || resp
      end

      # Cancel a scheduled email that has not yet been sent.
      # @return [Hash]
      def cancel(id)
        @client.request("DELETE", "/v1/emails/#{escape(id)}/cancel")
      end

      # Move a scheduled email to another time. +scheduled_at+ is an ISO 8601
      # String with an offset or Z, or a Time. Same rules as scheduling: in the
      # future, at most 90 days ahead. Only a scheduled email can be moved.
      # @return [Hash] { "id", "scheduledAt", "status" }
      def reschedule(id, scheduled_at)
        when_at = scheduled_at.respond_to?(:iso8601) ? scheduled_at.iso8601 : scheduled_at
        @client.request("PATCH", "/v1/emails/#{escape(id)}", body: { scheduledAt: when_at })
      end

      # What the email carried: filename, contentType, size. Quolle keeps the
      # record, not the files.
      # @return [Array<Hash>]
      def attachments(id)
        @client.request("GET", "/v1/emails/#{escape(id)}/attachments")["attachments"] || []
      end

      # A link that shows the email as sent, without account access. Lasts 24
      # hours unless +expires_in_hours:+ (1-168) says otherwise, and can't be
      # withdrawn early.
      # @return [Hash] { "url", "expiresAt" }
      def share(id, expires_in_hours: nil)
        body = expires_in_hours ? { expiresInHours: expires_in_hours } : {}
        @client.request("POST", "/v1/emails/#{escape(id)}/share", body: body)
      end

      private

      # Accept Ruby-idiomatic snake_case keys and map them to the API's
      # camelCase where they differ. Existing camelCase keys pass through.
      def normalize(params)
        out = {}
        params.each do |key, value|
          k = key.to_s
          k = "replyTo" if k == "reply_to"
          k = "scheduledAt" if k == "scheduled_at"
          k = "type" if k == "message_type"
          k = "topicId" if k == "topic_id"
          out[k] = value
        end
        out
      end

      # Path-segment encoding. (encode_www_form_component turned a space into
      # "+", which is a literal plus in a URL path.)
      def escape(id)
        id.to_s.b.gsub(/[^A-Za-z0-9\-._~]/) { |ch| format("%%%02X", ch.ord) }
      end
    end
  end
end
