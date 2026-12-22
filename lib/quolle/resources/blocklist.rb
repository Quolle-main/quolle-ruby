# frozen_string_literal: true

require_relative "path"

module Quolle
  module Resources
    # Addresses and domains you never want to mail (+client.blocklist+).
    # Needs a full-access API key.
    class Blocklist
      def initialize(client)
        @client = client
      end

      # @return [Hash] +data+ (the entries) and +limit+ (how many it can hold)
      def list
        @client.request("GET", "/v1/blocklist")
      end

      # Block an address (a@b.com) or a whole domain (b.com).
      def create(pattern)
        @client.request("POST", "/v1/blocklist", body: { pattern: pattern })
      end

      def remove(id)
        @client.request("DELETE", "/v1/blocklist/#{Path.escape(id)}")
      end
    end
  end
end
