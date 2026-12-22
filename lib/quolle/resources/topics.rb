# frozen_string_literal: true

require_relative "path"
require_relative "body"

module Quolle
  module Resources
    # Kinds of mail (product news, offers) a contact can opt out of one at a
    # time (+client.topics+). Needs a full-access API key.
    class Topics
      def initialize(client)
        @client = client
      end

      # @return [Array<Hash>] topics, each with how many people +optedOut+
      def list(include_archived: nil)
        @client.call("GET", "/v1/topics", query: { includeArchived: include_archived })["topics"] || []
      end

      def create(name, position: nil)
        @client.request("POST", "/v1/topics", body: Body.compact(name: name, position: position))
      end

      # Rename, reorder, or archive (+archived: true+) a topic.
      def update(id, name: nil, position: nil, archived: nil)
        @client.request("PATCH", "/v1/topics/#{Path.escape(id)}", body: Body.compact(name: name, position: position, archived: archived))
      end

      # Archive a topic. Its opt-outs are kept.
      def remove(id)
        @client.request("DELETE", "/v1/topics/#{Path.escape(id)}")
      end

      # @return [Hash] who opted out of this topic: +topic+ and +optOuts+
      def opt_outs(id)
        @client.request("GET", "/v1/topics/#{Path.escape(id)}/opt-outs")
      end
    end
  end
end
