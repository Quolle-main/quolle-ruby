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

    # Typed contact fields (+client.contacts.properties+). A declared field's
    # values must match its type on writes through the contacts API.
    class ContactProperties
      def initialize(client)
        @client = client
      end

      def list
        @client.request("GET", "/v1/contacts/properties")["properties"] || []
      end

      # Declare a field. Its key and type ("string", "number", "boolean" or
      # "date") are fixed once declared.
      def create(key:, type:, description: nil)
        body = Body.compact(key: key, type: type, description: description)
        @client.request("POST", "/v1/contacts/properties", body: body)["property"]
      end

      # Change a field's description (the only part that changes); nil clears it.
      def update(id, description:)
        @client.request("PATCH", "/v1/contacts/properties/#{Path.escape(id)}", body: { description: description })["property"]
      end

      # Remove a declaration. Contacts keep their values, now free-form.
      def remove(id)
        @client.request("DELETE", "/v1/contacts/properties/#{Path.escape(id)}")
      end
    end

    # Each CSV import and what came of it (+client.contacts.imports+).
    class ContactImports
      def initialize(client)
        @client = client
      end

      # +imports+ and +has_more+, newest first (50 by default, up to 100).
      def list(limit: nil, after: nil, before: nil)
        @client.call("GET", "/v1/contacts/imports", query: { limit: limit, after: after, before: before })
      end

      # One import, with its full +summary+.
      def get(id)
        @client.request("GET", "/v1/contacts/imports/#{Path.escape(id)}")["import"]
      end
    end

    # Contacts (+client.contacts+). A contact belongs to the account, once per
    # address; lists group them. Lists are +client.contacts.lists+, typed fields
    # +client.contacts.properties+ and CSV import history +client.contacts.imports+.
    # Where a method takes +ref+, pass the contact's id or its email address.
    # Needs a full-access API key.
    class Contacts
      # @return [ContactLists]
      attr_reader :lists
      # @return [ContactProperties]
      attr_reader :properties
      # @return [ContactImports]
      attr_reader :imports

      def initialize(client)
        @client = client
        @lists = ContactLists.new(client)
        @properties = ContactProperties.new(client)
        @imports = ContactImports.new(client)
      end

      # One page of a list's contacts, newest first: +contacts+ and +pagination+
      # (or +has_more+ when paging with +after:+/+before:+). 100 a page by
      # default, at most 500.
      def list(list_id, page: nil, limit: nil, after: nil, before: nil)
        query = { page: page, limit: limit, after: after, before: before }
        @client.call("GET", "/v1/contacts/#{Path.escape(list_id)}", query: query)
      end

      # Every contact in the account: +contacts+ and +has_more+, newest first
      # (100 by default, up to 500). +email:+ matches part of an address.
      def list_all(email: nil, list_id: nil, unsubscribed: nil, limit: nil, after: nil, before: nil)
        query = { email: email, listId: list_id, unsubscribed: unsubscribed, limit: limit, after: after, before: before }
        @client.call("GET", "/v1/contacts", query: query)
      end

      # One contact by id or address, with its +lists+ and +optedOutOfTopics+.
      def retrieve(ref)
        @client.request("GET", "/v1/contacts/#{Path.escape(ref)}")["contact"]
      end

      # Create a contact on no list, or on several (+list_ids:+, up to 20).
      def add(email:, first_name: nil, last_name: nil, phone: nil, metadata: nil, list_ids: nil)
        body = Body.compact(email: email, firstName: first_name, lastName: last_name, phone: phone,
                            metadata: metadata, listIds: list_ids)
        @client.request("POST", "/v1/contacts", body: body)
      end

      # Change a contact. +metadata:+ is merged (a nil value removes that key);
      # +unsubscribed:+ can only be true. +nil+ for a name or phone clears it.
      def update(ref, first_name: Body::UNSET, last_name: Body::UNSET, phone: Body::UNSET, metadata: nil, unsubscribed: nil)
        body = Body.nullable(firstName: first_name, lastName: last_name, phone: phone)
                   .merge(Body.compact(metadata: metadata, unsubscribed: unsubscribed))
        @client.request("PATCH", "/v1/contacts/#{Path.escape(ref)}", body: body)["contact"]
      end

      # Delete a contact from the account (off every list). Its suppression record stays.
      def delete(ref)
        @client.request("DELETE", "/v1/contacts/#{Path.escape(ref)}")
      end

      # Put a contact on a list: +contactId+, +listId+, +added+.
      def add_to_list(ref, list_id)
        @client.request("POST", "/v1/contacts/#{Path.escape(ref)}/lists/#{Path.escape(list_id)}")
      end

      # Take a contact off a list. It stays in the account.
      def remove_from_list(ref, list_id)
        @client.request("DELETE", "/v1/contacts/#{Path.escape(ref)}/lists/#{Path.escape(list_id)}")
      end

      # @return [Array<Hash>] the saved segments the contact matches now
      def segments(ref)
        @client.request("GET", "/v1/contacts/#{Path.escape(ref)}/segments")["segments"] || []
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
