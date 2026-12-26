# frozen_string_literal: true

require "json"
require "net/http"
require "securerandom"
require "uri"

require_relative "version"
require_relative "error"
require_relative "resources/emails"
require_relative "resources/webhooks"
require_relative "resources/domains"
require_relative "resources/api_keys"
require_relative "resources/contacts"
require_relative "resources/segments"
require_relative "resources/topics"
require_relative "resources/purchases"
require_relative "resources/offers"
require_relative "resources/suppressions"
require_relative "resources/blocklist"
require_relative "resources/campaigns"
require_relative "resources/automations"
require_relative "resources/templates"
require_relative "resources/request_logs"

module Quolle
  # The Quolle API client.
  #
  #   quolle = Quolle::Client.new(api_key: "qle_...")
  #   result = quolle.emails.send(
  #     from: "hello@mail.yourdomain.com",
  #     to: "customer@example.com",
  #     subject: "Welcome!",
  #     html: "<h1>Thanks for signing up</h1>"
  #   )
  #   puts result["id"]
  class Client
    DEFAULT_BASE_URL = "https://api.quolle.com"

    # @return [Quolle::Resources::Emails]
    attr_reader :emails
    # @return [Quolle::Resources::Webhooks]
    attr_reader :webhooks
    # @return [Quolle::Resources::Domains] sending domains (full-access key)
    attr_reader :domains
    # @return [Quolle::Resources::ApiKeys] API keys (full-access key)
    attr_reader :api_keys
    # @return [Quolle::Resources::Contacts] contacts, by id or address; lists are +contacts.lists+
    attr_reader :contacts
    # @return [Quolle::Resources::Segments] saved audience rules
    attr_reader :segments
    # @return [Quolle::Resources::Topics] kinds of mail a contact can opt out of
    attr_reader :topics, :purchases, :offers
    # @return [Quolle::Resources::Suppressions] addresses Quolle won't mail
    attr_reader :suppressions
    # @return [Quolle::Resources::Blocklist] addresses and domains you never want to mail
    attr_reader :blocklist
    # @return [Quolle::Resources::Campaigns] marketing campaigns (the API's /v1/broadcasts)
    attr_reader :campaigns
    # @return [Quolle::Resources::Automations] automations
    attr_reader :automations
    # @return [Quolle::Resources::Templates] email templates
    attr_reader :templates
    # @return [Quolle::Resources::RequestLogs] every request made with your keys in the last 30 days
    attr_reader :request_logs

    # 429s that retrying can't fix: the limit resets at a fixed time (midnight
    # UTC, the next billing period), not in seconds. Raised at once so the
    # caller can queue the send instead of blocking in a retry loop.
    NO_RETRY_CODES = %w[daily_quota_exceeded warmup_limit_exceeded monthly_quota_exceeded].freeze
    # A Retry-After longer than this (seconds) means "not soon": raise instead
    # of sleeping through it.
    MAX_RETRY_WAIT = 60

    # @param api_key [String, nil] your API key (falls back to QUOLLE_API_KEY)
    # @param base_url [String]
    # @param timeout [Integer] per-request timeout in seconds
    # @param max_retries [Integer] retries for transient failures (default 3)
    def initialize(api_key: nil, base_url: DEFAULT_BASE_URL, timeout: 30, max_retries: 3)
      @api_key = api_key || ENV["QUOLLE_API_KEY"]
      raise ArgumentError, "A Quolle API key is required (pass api_key: or set QUOLLE_API_KEY)" if @api_key.nil? || @api_key.empty?

      @base_url = base_url.sub(%r{/+\z}, "")
      @timeout = timeout
      @max_retries = max_retries
      @emails = Resources::Emails.new(self)
      @webhooks = Resources::Webhooks.new(self)
      @domains = Resources::Domains.new(self)
      @api_keys = Resources::ApiKeys.new(self)
      @contacts = Resources::Contacts.new(self)
      @segments = Resources::Segments.new(self)
      @topics = Resources::Topics.new(self)
      @purchases = Resources::Purchases.new(self)
      @offers = Resources::Offers.new(self)
      @suppressions = Resources::Suppressions.new(self)
      @blocklist = Resources::Blocklist.new(self)
      @campaigns = Resources::Campaigns.new(self)
      @automations = Resources::Automations.new(self)
      @templates = Resources::Templates.new(self)
      @request_logs = Resources::RequestLogs.new(self)
    end

    # Perform an authenticated request and return the parsed JSON body.
    #
    # Transient failures (HTTP 429 and 5xx, plus network errors) are retried with
    # exponential backoff, honoring Retry-After on 429. To avoid double-sending, a
    # POST is only retried on a 5xx/network error when an Idempotency-Key is
    # present; a 429 (never processed) is always safe to retry.
    #
    # @raise [Quolle::Error] on a non-2xx response or transport failure after retries
    # @return [Hash]
    def request(method, path, body: nil, headers: {})
      call(method, path, body: body, headers: headers)
    end

    # A request to any API path, with the same retries and errors as every
    # other call.
    #
    # +body+ is sent as JSON; +form+ as multipart/form-data instead, where a
    # value is a String field or a file Hash (+content:+, +filename:+,
    # +content_type:+). +query+ becomes the query string (nil values are left
    # out). +response: :text+ returns the raw body (e.g. CSV) instead of
    # parsed JSON; +response: :bytes+ returns it as a binary String (e.g. a PDF).
    #
    #   usage = quolle.call("GET", "/v1/usage")
    def call(method, path, body: nil, form: nil, query: nil, headers: {}, response: :json)
      params = (query || {}).reject { |_, v| v.nil? }.transform_values { |v| v == true || v == false ? v.to_s : v }
      path = "#{path}?#{URI.encode_www_form(params)}" unless params.empty?
      payload, content_type =
        if form
          multipart(form)
        elsif !body.nil?
          [JSON.generate(body), "application/json"]
        else
          [nil, "application/json"]
        end

      uri = URI.parse("#{@base_url}#{path}")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @timeout
      http.read_timeout = @timeout

      klass = {
        "GET" => Net::HTTP::Get,
        "POST" => Net::HTTP::Post,
        "PUT" => Net::HTTP::Put,
        "PATCH" => Net::HTTP::Patch,
        "DELETE" => Net::HTTP::Delete
      }.fetch(method.upcase)

      idempotent = %w[GET DELETE].include?(method.upcase)
      has_idem = headers.keys.any? { |k| k.to_s.downcase == "idempotency-key" }

      last_error = nil
      (0..@max_retries).each do |attempt|
        req = klass.new(uri.request_uri)
        req["Authorization"] = "Bearer #{@api_key}"
        req["Content-Type"] = content_type
        req["Accept"] =
          case response
          when :text then "text/csv, text/plain, */*"
          when :bytes then "*/*"
          else "application/json"
          end
        req["User-Agent"] = "quolle-ruby/#{Quolle::VERSION}"
        headers.each { |k, v| req[k] = v }
        req.body = payload unless payload.nil?

        begin
          resp = http.request(req)
        rescue StandardError => e
          last_error = Quolle::Error.new("Network error: #{e.message}")
          if attempt < @max_retries && (idempotent || has_idem)
            sleep(backoff(attempt, nil))
            next
          end
          raise last_error
        end

        status = resp.code.to_i
        # A file: return its bytes as they came, before any attempt to read JSON.
        return resp.body.to_s.b if (200..299).cover?(status) && response == :bytes

        json_ok = true
        parsed =
          if resp.body.to_s.empty?
            {}
          else
            begin
              JSON.parse(resp.body)
            rescue JSON::ParserError
              json_ok = false
              {}
            end
          end

        return resp.body.to_s if (200..299).cover?(status) && response == :text

        if (200..299).cover?(status)
          # A 2xx that isn't JSON (a proxy page, a truncated body) is an error,
          # not an empty success.
          unless json_ok
            raise Quolle::Error.new("Unexpected non-JSON response from the Quolle API",
                                    status_code: status, data: { "body" => resp.body.to_s[0, 500] })
          end
          return parsed
        end

        message = parsed.delete("error") || "Request failed with status #{status}"
        code = parsed.delete("code")
        last_error = Quolle::Error.new(message, status_code: status, data: parsed, code: code)
        retryable = (status == 429 && !NO_RETRY_CODES.include?(code)) ||
                    ((500..504).cover?(status) && (idempotent || has_idem))
        wait = backoff(attempt, resp["Retry-After"])
        if attempt < @max_retries && retryable && wait <= MAX_RETRY_WAIT
          sleep(wait)
          next
        end
        raise last_error
      end

      raise(last_error || Quolle::Error.new("Request failed"))
    end

    private

    # A multipart body and its Content-Type: Strings as fields, Hashes
    # (+content:+, +filename:+, +content_type:+) as files.
    def multipart(form)
      boundary = "quolle-#{SecureRandom.hex(16)}"
      out = +"".b
      form.each do |name, value|
        next if value.nil?

        out << "--#{boundary}\r\n"
        if value.is_a?(Hash)
          out << %(Content-Disposition: form-data; name="#{name}"; filename="#{value[:filename] || "file"}"\r\n)
          out << "Content-Type: #{value[:content_type] || "application/octet-stream"}\r\n\r\n"
          out << value[:content].to_s.b
        else
          out << %(Content-Disposition: form-data; name="#{name}"\r\n\r\n)
          out << value.to_s.b
        end
        out << "\r\n"
      end
      out << "--#{boundary}--\r\n"
      [out, "multipart/form-data; boundary=#{boundary}"]
    end

    # Seconds to wait before the next retry: Retry-After if given, else
    # exponential backoff (0.5, 1, 2, …) capped at 8s, with jitter.
    def backoff(attempt, retry_after)
      if retry_after && retry_after.to_s =~ /\A\d+\z/
        return retry_after.to_i
      end

      [0.5 * (2**attempt), 8.0].min + rand * 0.25
    end
  end
end
