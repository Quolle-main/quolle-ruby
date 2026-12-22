# frozen_string_literal: true

require_relative "path"

module Quolle
  module Resources
    # Saved audience rules (+client.segments+). Use one in a campaign with
    # +segment_id:+. Needs a full-access API key.
    class Segments
      def initialize(client)
        @client = client
      end

      # @return [Array<Hash>] every segment, with how many +contacts+ it matches now
      def list
        @client.request("GET", "/v1/segments")["segments"] || []
      end

      def create(name, rule)
        @client.request("POST", "/v1/segments", body: { name: name, rule: rule })
      end

      def update(id, name, rule)
        @client.request("PUT", "/v1/segments/#{Path.escape(id)}", body: { name: name, rule: rule })
      end

      def remove(id)
        @client.request("DELETE", "/v1/segments/#{Path.escape(id)}")
      end

      # @return [Hash] the fields a rule can test, including your contacts' custom fields
      def fields
        @client.request("GET", "/v1/segments/fields")
      end

      # How many contacts a rule would match (+total+, +sample+), without saving it.
      def preview(rule)
        @client.request("POST", "/v1/segments/preview", body: { rule: rule })
      end

      # The contacts a segment matches now: +total+ and +contacts+ (100 by default, at most 500).
      def contacts(id, limit: nil)
        @client.call("GET", "/v1/segments/#{Path.escape(id)}/contacts", query: { limit: limit })
      end
    end
  end
end
