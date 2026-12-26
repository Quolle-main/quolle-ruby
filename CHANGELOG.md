# Changelog

All notable changes to this package. Versions follow [Semantic Versioning](https://semver.org).

## 1.6.0 — 2026-12-26

### Added
- `purchases.report`, `list`, `get` and `refund`: tell Quolle about orders and see which campaign earned each (its coupon code, else the last campaign clicked within 7 days).
- `offers.create`, `list`, `get`, `update`, `upload_codes`, `list_codes`, `check_code` and `redeem_code`: coupon offers that give every recipient their own code.
- `offer_id:` on `campaigns.create`, `create_draft` and `update_draft`; `offer` and `revenue` on `campaigns.get`.

## 1.5.0 — 2026-12-24

### Added
- Sending: `cc:`, `bcc:`, several `reply_to:` addresses (up to 10), your own `headers:` (up to 12), and `topic_id:` on `emails.send`.
- `emails.reschedule(id, scheduled_at)`, `emails.attachments(id)` and `emails.share(id, expires_in_hours:)`.
- Campaign drafts: `campaigns.create_draft`, `update_draft`, `duplicate`, `delete_draft` and `send_draft`. A draft's content is on `get(id)["draft"]`. `campaigns.list(limit:, after:, before:)` and `campaigns.list_page` with `has_more`.
- Account-wide contacts: `contacts.list_all`, `retrieve`, `add`, `update`, `delete`, `add_to_list`, `remove_from_list` and `segments`, by id or email address. `contacts.properties` (typed fields) and `contacts.imports` (CSV import history). `contacts.list` takes `after:` / `before:`.
- `request_logs.list` and `request_logs.get(id)`: every request made with your keys in the last 30 days.
- `api_keys.rename`, `templates.publish`, `templates.duplicate`, `suppressions.create_many` and `suppressions.remove_many`.
- `domains.records(id, check: true)`: each record's DNS status and the value found.

## 1.4.0 — 2026-12-24

### Added
- `campaigns.resume(id)`: send the rest of a campaign your account stopped part-way (an unpaid or lapsed plan, a plan limit, a sending domain that stopped verifying). The API re-checks those first.
- `hold` on `campaigns.list` and `campaigns.get` (documented): why a campaign is held, or a due scheduled one is waiting, and whether you can resume it.
- `campaigns.links(id)`: which links readers clicked. `campaigns.report(id, format:, tz:)`: the PDF or Excel report as a binary String. `campaigns.from_template(template_id)`, and `template_id:` on `create`.
- `call(..., response: :bytes)` for any binary response.

### Changed
- `campaigns.cancel` also cancels a held campaign.

## 1.3.1 — 2026-12-22

### Fixed
- `contacts.create` is documented as the API behaves: an address already on that list comes back as `{"duplicate" => true, "contact" => {...}}` and nothing changes, not "now also on the list". A likely mistyped address carries a `warning` hash. No code changes.

## 1.3.0 — 2026-12-22

The SDK now covers the whole public API, not just sending. Nothing that worked in 1.2 changes.

### Added
- `quolle.contacts`: `list`, `create`, `remove`, `resend_confirmation`, and `import` for CSV files (`file:` path or `csv:` contents, sent as a multipart upload, with the required `consent:` and optional `typos:`). `quolle.contacts.lists`: `list`, `create`, `update` (incl. double opt-in), `remove`, `signup_form`, `set_signup_form`.
- `quolle.segments`: `list`, `create`, `update`, `remove`, `fields`, `preview`, `contacts`.
- `quolle.topics`: `list`, `create`, `update`, `remove`, `opt_outs`.
- `quolle.suppressions`: `list`, `create`, `remove`. `quolle.blocklist`: `list`, `create`, `remove`.
- `quolle.campaigns` (the API's `/v1/broadcasts`): `list`, `create` (with `idempotency_key:`), `get`, `cancel`, `preflight`, `preview`, `test`, `recipients`, `recipient`, `export_recipients` (CSV text), `send_time_insights`, `plan_usage`.
- `quolle.automations`: `list`, `create`, `get`, `update`, `enable`, `disable`, `archive`, `duplicate`, `runs`, `stats`, `test`, `cancel_run`, and `STEP_TYPES`.
- `quolle.templates`: `list`, `create`, `get`, `update`, `remove`, `versions`, `version`, `stats`, `timeseries`. Needs the Quolle API to accept API keys on `/v1/templates` (live from 22 Dec 2026).
- `quolle.domains`: `status`, `set_tracking`, `set_tracking_domain`, `verify_tracking_domain`, `remove_tracking_domain`, `share_records`.
- `quolle.call(method, path, body:, form:, query:, headers:, response:)` for any route, with the same retries and errors. `request` still works.

### Fixed
- `PUT` requests: the client had no `PUT`, which several of the new routes use.

Settings that can be cleared send `null` when passed `nil`, and are left out when not passed. All of these need a full-access API key; a sending-only key gets `restricted_api_key`.

## 1.2.0 — 2026-10-29

### Added
- `quolle.domains`: `list`, `create`, `get`, `records`, `verify`, `remove`. Add a sending domain, get its DNS records, check DNS on demand, and see verification and warm-up state.
- `quolle.api_keys`: `list`, `create`, `remove`. Create keys (full access or sending-only, optionally limited to some domains, optionally expiring) and revoke them.
- `quolle.webhooks` manages endpoints as well as verifying deliveries: `list`, `create`, `get`, `update`, `remove`, `test`, `deliveries`, `redeliver`, `rotate_secret`, `events`.

These need a full-access API key; a sending-only key gets `restricted_api_key`. Requires Quolle API support for API-key access to `/v1/keys` and `/v1/webhooks` (live from 29 Oct 2026).

## 1.1.0 — 2026-10-29

### Added
- `Quolle::Error#code`: the API's machine-readable error code.
- `emails.create` (same as `emails.send`, which shadows `Object#send`).
- `type:` / `message_type:` for marketing mail.

### Changed
- Quota limits are no longer retried. `daily_quota_exceeded` and `warmup_limit_exceeded` (and any 429 whose `Retry-After` is over 60 seconds) are raised at once with their code, instead of the client waiting, possibly for hours, before failing. Ordinary rate limits are still retried.
- **Requires Ruby 3.3+** (was 2.7). Older Rubies are past end of life; Bundler keeps them on 1.0.x.
- A 2xx response that isn't JSON now raises instead of returning `{}`.

### Fixed
- Ids are path-encoded (form encoding turned spaces into `+`).

## 1.0.0

First release, with attachments.
