# frozen_string_literal: true

require_relative "path"

module Quolle
  module Resources
    # Addresses Quolle won't mail (+client.suppressions+). Needs a full-access API key.
    class Suppressions
      def initialize(client)
        @client = client
      end

      # One page: +data+, +total+ and +nextCursor+ (pass it as +cursor:+ for the
      # next). 50 a page by default, at most 100. +since:+ is ISO 8601.
      def list(email: nil, reason: nil, since: nil, cursor: nil, limit: nil)
        @client.call("GET", "/v1/suppressions",
                     query: { email: email, reason: reason, since: since, cursor: cursor, limit: limit })
      end

      # Stop mailing an address.
      def create(email)
        @client.request("POST", "/v1/suppressions", body: { email: email })
      end

      # Suppress up to 100 addresses: +suppressed+ and +data+. One already
      # suppressed keeps its reason.
      def create_many(emails)
        @client.request("POST", "/v1/suppressions/batch", body: { emails: emails.to_a })
      end

      # Remove up to 100 addresses, each by the same rules as #remove:
      # +removed+, and +failed+ with each address's +code+ and +error+.
      def remove_many(emails)
        @client.request("POST", "/v1/suppressions/batch/remove", body: { emails: emails.to_a })
      end

      # Mail an address again. Refused for complaints and unsubscribes (only
      # the recipient can undo those) and limited for bounces.
      def remove(email)
        @client.request("DELETE", "/v1/suppressions/#{Path.escape(email)}")
      end
    end
  end
end
