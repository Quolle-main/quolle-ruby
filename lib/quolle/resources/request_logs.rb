# frozen_string_literal: true

require_relative "path"

module Quolle
  module Resources
    # Every request made with your API keys in the last 30 days
    # (+client.request_logs+): status, timing, and for an error the code and
    # message returned. Bodies aren't recorded. Needs a full-access API key.
    class RequestLogs
      def initialize(client)
        @client = client
      end

      # +data+ and +has_more+, newest first (50 by default, up to 100).
      # +status:+ is an exact code (422) or a class ("4xx").
      def list(status: nil, method: nil, api_key_id: nil, limit: nil, after: nil, before: nil)
        query = { status: status, method: method, apiKeyId: api_key_id, limit: limit, after: after, before: before }
        @client.call("GET", "/v1/request-logs", query: query)
      end

      def get(id)
        @client.request("GET", "/v1/request-logs/#{Path.escape(id)}")["log"]
      end
    end
  end
end
