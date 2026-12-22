# frozen_string_literal: true

require_relative "path"
require_relative "body"

module Quolle
  module Resources
    # Automations (+client.automations+): a trigger, then emails, waits and
    # branches. Build and test one, then +enable+ it. Needs a full-access API key.
    #
    # +steps:+ is an array of +{ key:, type:, config: }+ and +connections:+ an
    # array of +{ from:, to: }+ (plus +type:+ for a condition's branch). Step
    # types are STEP_TYPES. Common configs:
    # - trigger: +{ on: "event", eventName: … }+, +{ on: "list", listId: … }+
    #   or +{ on: "date", dateField: …, offsetDays: … }+
    # - send_email: +{ template: "<slug>", from: "Acme <hello@…>" }+
    # - delay: +{ duration: "2d" }+
    class Automations
      include Body

      # The step types the API accepts.
      STEP_TYPES = %w[trigger delay send_email condition wait_for_event contact_update contact_delete
                      add_to_topic add_to_list webhook].freeze

      def initialize(client)
        @client = client
      end

      # @return [Hash] +automations+ that aren't archived, with run counts, and +enrolledContacts+
      def list
        @client.request("GET", "/v1/automations")
      end

      # Create an automation. It starts as a draft: +enable+ turns it on.
      def create(name:, steps:, connections:, topic_id: UNSET, layout: nil)
        body = Body.compact(name: name, steps: steps, connections: connections, layout: layout)
                   .merge(Body.nullable(topicId: topic_id))
        @client.request("POST", "/v1/automations", body: body)
      end

      # @return [Hash] an automation and its graph
      def get(id)
        @client.request("GET", path(id))
      end

      # Change an automation. Runs in progress finish on the version they started on.
      def update(id, name: nil, steps: nil, connections: nil, topic_id: UNSET, layout: nil)
        body = Body.compact(name: name, steps: steps, connections: connections, layout: layout)
                   .merge(Body.nullable(topicId: topic_id))
        @client.request("PATCH", path(id), body: body)
      end

      # Turn an automation on. For one that starts on an event, +event+ is the name to send.
      def enable(id) = @client.request("POST", "#{path(id)}/enable")

      # Turn an automation off. Runs already in progress finish.
      def disable(id) = @client.request("POST", "#{path(id)}/disable")

      # Archive an automation and cancel its live runs.
      def archive(id) = @client.request("POST", "#{path(id)}/archive")

      # Copy an automation, as a new draft.
      def duplicate(id) = @client.request("POST", "#{path(id)}/duplicate")

      # @return [Array<Hash>] runs and where each one is (50 by default, at most 200)
      def runs(id, status: nil, limit: nil)
        @client.call("GET", "#{path(id)}/runs", query: { status: status, limit: limit })["runs"] || []
      end

      # @return [Hash] results per step: how many reached it, and opens and clicks for emails
      def stats(id) = @client.request("GET", "#{path(id)}/stats")

      # Run an automation for one contact (by +email:+ or +contact_id:+),
      # optionally sending to yourself.
      def test(id, email: nil, contact_id: nil, payload: nil, events: nil, send_to_me: nil)
        body = Body.compact(email: email, contactId: contact_id, payload: payload, events: events, sendToMe: send_to_me)
        @client.request("POST", "#{path(id)}/test", body: body)
      end

      # Stop one contact's run.
      def cancel_run(run_id)
        @client.request("POST", "/v1/automations/runs/#{Path.escape(run_id)}/cancel")
      end

      private

      def path(id) = "/v1/automations/#{Path.escape(id)}"
    end
  end
end
