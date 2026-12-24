# frozen_string_literal: true

require_relative "path"
require_relative "body"

module Quolle
  module Resources
    # Email templates (+client.templates+). Send with one by passing its slug:
    # +emails.send(..., template: "welcome", variables: { ... })+. Needs a
    # full-access API key.
    class Templates
      include Body

      def initialize(client)
        @client = client
      end

      # @return [Array<Hash>] every template, without the bodies (use +get+ for those)
      def list
        @client.request("GET", "/v1/templates")["templates"] || []
      end

      # Create a template. +body:+ is Handlebars, checked when saved so a broken
      # one can't reach a send. +layout:+ is a layout's slug.
      def create(slug:, name:, subject:, body:, text_body: nil, layout: nil, draft: nil)
        payload = Body.compact(slug: slug, name: name, subject: subject, body: body, textBody: text_body,
                               layout: layout, draft: draft)
        @client.request("POST", "/v1/templates", body: payload)["template"]
      end

      def get(id)
        @client.request("GET", path(id))["template"]
      end

      # Change a template; each save keeps the previous version. +text_body: nil+
      # removes the plain-text version and +layout: nil+ detaches the layout.
      def update(id, slug: nil, name: nil, subject: nil, body: nil, text_body: UNSET, layout: UNSET, draft: nil)
        payload = Body.compact(slug: slug, name: name, subject: subject, body: body, draft: draft)
                      .merge(Body.nullable(textBody: text_body, layout: layout))
        @client.request("PUT", path(id), body: payload)["template"]
      end

      def remove(id)
        @client.request("DELETE", path(id))
      end

      # Publish a draft so it can be sent. Changes nothing else and writes no version.
      def publish(id)
        @client.request("POST", "#{path(id)}/publish")["template"]
      end

      # Copy a template as a draft with its own history. +slug:+ defaults to
      # the original's plus "-copy", +name:+ to the original's plus "(copy)".
      def duplicate(id, slug: nil, name: nil)
        @client.request("POST", "#{path(id)}/duplicate", body: Body.compact(slug: slug, name: name))["template"]
      end

      # @return [Array<Hash>] version history, newest first
      def versions(id)
        @client.request("GET", "#{path(id)}/versions")["versions"] || []
      end

      # @return [Hash] one past version, with its body
      def version(id, version_id)
        @client.request("GET", "#{path(id)}/versions/#{Path.escape(version_id)}")["version"]
      end

      # How mail sent with this template performed, between +from:+ and +to:+ (ISO 8601).
      def stats(id, from: nil, to: nil)
        @client.call("GET", "#{path(id)}/stats", query: { from: from, to: to })
      end

      # The same figures over time.
      def timeseries(id, from: nil, to: nil)
        @client.call("GET", "#{path(id)}/stats/timeseries", query: { from: from, to: to })
      end

      private

      def path(id) = "/v1/templates/#{Path.escape(id)}"
    end
  end
end
