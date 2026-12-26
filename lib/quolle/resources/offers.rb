# frozen_string_literal: true

require_relative "path"
require_relative "body"

module Quolle
  module Resources
    # Coupon offers (+client.offers+). Attach one to a campaign with
    # +offer_id:+ and each recipient gets their own code, shown where the
    # message has +{{offerCode}}+.
    class Offers
      UNSET = Body::UNSET

      def initialize(client)
        @client = client
      end

      # @return [Array<Hash>] offers, each with +codes+: how many are given, used and left
      def list(include_archived: nil)
        @client.call("GET", "/v1/offers", query: { includeArchived: include_archived })["data"] || []
      end

      # Create an offer: +{"offer", "upload"}+. +kind: "generated"+ makes a
      # unique code per recipient (+prefix: "XMAS"+ gives XMAS-7KQ2MP4D);
      # +kind: "uploaded"+ hands out your own +codes:+, one per recipient (up to
      # 10,000 here; more with #upload_codes).
      def create(name:, kind:, description: nil, prefix: nil, expires_at: nil, codes: nil)
        body = Body.compact(name: name, kind: kind, description: description, prefix: prefix,
                            expiresAt: expires_at, codes: codes)
        @client.request("POST", "/v1/offers", body: body)
      end

      def get(id)
        @client.request("GET", "/v1/offers/#{Path.escape(id)}")["offer"]
      end

      # Rename, change expiry, or withdraw (+archived: true+). +nil+ clears the
      # description or expiry.
      def update(id, name: nil, description: UNSET, expires_at: UNSET, archived: nil)
        body = Body.compact(name: name, archived: archived)
                   .merge(Body.nullable(description: description, expiresAt: expires_at))
        @client.request("PATCH", "/v1/offers/#{Path.escape(id)}", body: body)["offer"]
      end

      # Add your own codes to an uploaded offer, up to 10,000 at a time:
      # +{"upload" => {"added", "duplicates", "invalid"}, "offer"}+.
      def upload_codes(id, codes)
        @client.request("POST", "/v1/offers/#{Path.escape(id)}/codes", body: { codes: codes })
      end

      # An offer's codes: +{"data" => [...], "has_more" => bool}+. +status:+ is
      # "all", "available", "assigned" or "redeemed".
      def list_codes(id, status: nil, limit: nil, after: nil, before: nil)
        r = @client.call("GET", "/v1/offers/#{Path.escape(id)}/codes",
                         query: { status: status, limit: limit, after: after, before: before })
        { "data" => r["data"] || [], "has_more" => r["has_more"] || false }
      end

      # For a checkout: +valid+, and if not, +reason+ ("redeemed", "expired",
      # "archived"), plus who it was given to and in which campaign.
      def check_code(code)
        @client.request("GET", "/v1/offers/codes/#{Path.escape(code.strip)}")["code"]
      end

      # Spend a code. Raises a Quolle::Error with status 409 when already used,
      # 422 when expired or withdrawn.
      def redeem_code(code, order_id: nil)
        @client.request("POST", "/v1/offers/codes/#{Path.escape(code.strip)}/redeem",
                        body: Body.compact(orderId: order_id))["code"]
      end
    end
  end
end
