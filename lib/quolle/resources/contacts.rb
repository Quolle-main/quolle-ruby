# frozen_string_literal: true

require_relative "path"
require_relative "body"

module Quolle
  module Resources
    # Contact lists (+client.contacts.lists+). Needs a full-access API key.
    class ContactLists
      include Body

      def initialize(client)
        @client = client
      end

      # @return [Array<Hash>] every list, with its +contactCount+
      def list
        @client.request("GET", "/v1/contacts/lists")["lists"] || []
      end

      def create(name)
        @client.request("POST", "/v1/contacts/lists", body: { name: name })
      end

      # Rename a list, or turn double opt-in on or off. With double opt-in, new
      # contacts get a confirmation email and stay pending until they click it.
      def update(id, name: nil, double_opt_in: nil, double_opt_in_from: UNSET, double_opt_in_redirect: UNSET)
        body = Body.compact(name: name, doubleOptIn: double_opt_in)
                   .merge(Body.nullable(doubleOptInFrom: double_opt_in_from, doubleOptInRedirect: double_opt_in_redirect))
        @client.request("PATCH", "/v1/contacts/lists/#{Path.escape(id)}", body: body)
      end

      # Delete a list. Its contacts stay on the account.
      def remove(id)
        @client.request("DELETE", "/v1/contacts/lists/#{Path.escape(id)}")
      end

      # @return [Hash] the website sign-up form: +enabled+, +endpoint+, +embedHtml+, …
      def signup_form(id)
        @client.request("GET", "/v1/contacts/lists/#{Path.escape(id)}/signup-form")
      end

      # Turn the sign-up form on or off, limit which sites may post to it, or rotate its key.
      def set_signup_form(id, enabled:, origins: nil, redirect_url: UNSET, rotate: nil)
        body = Body.compact(enabled: enabled, origins: origins, rotate: rotate).merge(Body.nullable(redirectUrl: redirect_url))
        @client.request("PUT", "/v1/contacts/lists/#{Path.escape(id)}/signup-form", body: body)
      end
    end

    # Contacts on lists (+client.contacts+). Lists are +client.contacts.lists+.
    # Needs a full-access API key.
    class Contacts
      # @return [ContactLists]
      attr_reader :lists

      def initialize(client)
        @client = client
        @lists = ContactLists.new(client)
      end

      # One page of a list's contacts, newest first: +contacts+ and +pagination+.
      # 100 a page by default, at most 500.
      def list(list_id, page: nil, limit: nil)
        @client.call("GET", "/v1/contacts/#{Path.escape(list_id)}", query: { page: page, limit: limit })
      end

      # Add a contact to a list. +metadata+ holds custom fields, usable in
      # segments and merge tags.
      #
      # Returns the contact when the call added it (new, or an existing contact
      # joining this list). An address already on this list is left as it is
      # and comes back as +{"duplicate" => true, "contact" => {...}}+. A likely
      # mistyped address (gamil.com) is still added, with a +warning+ hash:
      # code, message, suggestion, confidence.
      def create(list_id, email:, first_name: nil, last_name: nil, metadata: nil)
        body = Body.compact(email: email, firstName: first_name, lastName: last_name, metadata: metadata)
        @client.request("POST", "/v1/contacts/#{Path.escape(list_id)}", body: body)
      end

      # Take a contact off a list.
      def remove(list_id, contact_id)
        @client.request("DELETE", "/v1/contacts/#{Path.escape(list_id)}/#{Path.escape(contact_id)}")
      end

      # Send a pending contact's double opt-in confirmation again.
      def resend_confirmation(list_id, contact_id)
        @client.request("POST", "/v1/contacts/#{Path.escape(list_id)}/#{Path.escape(contact_id)}/resend-confirmation")
      end

      # Import a CSV (with an +email+ column) into a list.
      #
      # Give the CSV as +file:+ (a path) or +csv:+ (its contents). +consent:+
      # says how these people agreed to hear from you, and is required:
      # bought, rented or scraped lists can't be imported. Known misspelled
      # domains (gamil.com) are skipped unless +typos:+ is "fix" or "keep".
      # Extra columns become custom fields.
      #
      #   quolle.contacts.import(list_id, file: "customers.csv", consent: "customers")
      def import(list_id, consent:, file: nil, csv: nil, typos: nil, filename: nil)
        if file
          content = File.binread(file)
          filename ||= File.basename(file)
        elsif csv
          content = csv
          filename ||= "contacts.csv"
        else
          raise ArgumentError, "Pass the CSV as file: (a path) or csv: (its contents)"
        end
        form = {
          "file" => { content: content, filename: filename, content_type: "text/csv" },
          "consent" => consent,
          "typos" => typos
        }
        @client.call("POST", "/v1/contacts/#{Path.escape(list_id)}/import", form: form)
      end
    end
  end
end
