# frozen_string_literal: true

require_relative "path"

module Quolle
  module Resources
    # Sending domains (+client.domains+). Needs a full-access API key.
    class Domains
      def initialize(client)
        @client = client
      end

      # @return [Array<Hash>] every sending domain, with verification and warm-up state
      def list
        @client.request("GET", "/v1/domains")["domains"] || []
      end

      # Add a domain (e.g. "mail.example.com").
      # @return [Hash] +domain+ and the +dnsRecords+ to publish
      def create(domain)
        @client.request("POST", "/v1/domains", body: { domain: domain })
      end

      # @return [Hash] one domain
      def get(id)
        @client.request("GET", "/v1/domains/#{Path.escape(id)}")["domain"]
      end

      # The DNS records to publish. With +check: true+ each record also carries
      # its DNS +status+ (ok, missing or wrong) and the value +found+. While
      # another account holds the domain, the answer has a +claim+ note.
      # @return [Hash]
      def records(id, check: false)
        @client.call("GET", "/v1/domains/#{Path.escape(id)}/records", query: check ? { check: "true" } : nil)
      end

      # Check DNS again now instead of waiting for the next automatic check.
      def verify(id)
        @client.request("POST", "/v1/domains/#{Path.escape(id)}/recheck")
      end

      # Verification state of one domain, without checking DNS again.
      def status(id)
        @client.request("GET", "/v1/domains/#{Path.escape(id)}/status")
      end

      # Turn open and click tracking on or off for mail from this domain.
      def set_tracking(id, enabled)
        @client.request("PATCH", "/v1/domains/#{Path.escape(id)}/tracking", body: { enabled: enabled })
      end

      # Serve tracked links from your own subdomain (e.g. links.example.com).
      # Returns the CNAME to publish; then +verify_tracking_domain+.
      def set_tracking_domain(id, tracking_domain)
        @client.request("PUT", "/v1/domains/#{Path.escape(id)}/tracking-domain", body: { trackingDomain: tracking_domain })
      end

      # Check the tracking domain's DNS now.
      def verify_tracking_domain(id)
        @client.request("POST", "/v1/domains/#{Path.escape(id)}/tracking-domain/verify")
      end

      # Go back to Quolle's own tracking domain.
      def remove_tracking_domain(id)
        @client.request("DELETE", "/v1/domains/#{Path.escape(id)}/tracking-domain")
      end

      # Email the DNS records to whoever manages DNS, with an optional note.
      def share_records(id, email:, message: nil)
        body = { email: email }
        body[:message] = message if message
        @client.request("POST", "/v1/domains/#{Path.escape(id)}/share-records", body: body)
      end

      # Remove a domain. Mail can no longer be sent from it.
      def remove(id)
        @client.request("DELETE", "/v1/domains/#{Path.escape(id)}")
      end
    end
  end
end
