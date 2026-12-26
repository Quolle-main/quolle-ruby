# frozen_string_literal: true

require_relative "path"
require_relative "body"

module Quolle
  module Resources
    # Tell Quolle about orders (+client.purchases+). Each is credited to the
    # campaign whose coupon code was used, else the last campaign the buyer
    # clicked in the 7 days before buying.
    class Purchases
      def initialize(client)
        @client = client
      end

      # Report a paid order: +{"purchase", "duplicate"}+.
      #
      # +amount:+ is in major units (15000.5 is ₦15,000.50); +currency:+
      # defaults to NGN. Give the buyer's +email:+ or a +contact_id:+. +code:+ is
      # the coupon code used, if any. Safe to retry: the same +order_id:+ is
      # recorded once, and a repeat answers +duplicate: true+.
      def report(order_id:, amount:, email: nil, contact_id: nil, currency: nil, code: nil, occurred_at: nil, metadata: nil)
        body = Body.compact(orderId: order_id, amount: amount, email: email, contactId: contact_id, currency: currency,
                            code: code, occurredAt: occurred_at, metadata: metadata)
        @client.request("POST", "/v1/purchases", body: body)
      end

      # Newest first: +{"data" => [...], "has_more" => bool}+.
      def list(campaign_id: nil, email: nil, limit: nil, after: nil, before: nil)
        r = @client.call("GET", "/v1/purchases",
                         query: { campaignId: campaign_id, email: email, limit: limit, after: after, before: before })
        { "data" => r["data"] || [], "has_more" => r["has_more"] || false }
      end

      # One purchase, by your order id.
      def get(order_id)
        @client.request("GET", "/v1/purchases/#{Path.escape(order_id)}")["purchase"]
      end

      # It stops counting toward revenue and the buyer's purchase count.
      def refund(order_id)
        @client.request("POST", "/v1/purchases/#{Path.escape(order_id)}/refund")["purchase"]
      end
    end
  end
end
