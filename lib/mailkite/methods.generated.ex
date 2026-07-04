# AUTO-GENERATED from sdks/spec/api.json by sdks/gen/methods-codegen.mjs — DO NOT EDIT.
defmodule MailKite.Methods do
  @moduledoc "HTTP method surface, generated from the API spec. Each function takes the client first."
  alias MailKite.Client

  @doc "Send a message over a verified domain. Pass `templateId` (+ optional `templateData`) to send from a saved or base template."
  def send(client, message) do
    Client.request(client, "POST", "/v1/send", message)
  end

  @doc "List your saved email templates (light metadata only — no body). Use getTemplate for the full template."
  def list_templates(client) do
    Client.request(client, "GET", "/api/templates")
  end

  @doc "List the premade base templates (light metadata). Clone one with createTemplate({ baseId }) or send from it directly via send({ templateId })."
  def list_base_templates(client) do
    Client.request(client, "GET", "/api/templates/base")
  end

  @doc "Get one template (full: subject, html, text, theme). Works for your templates (tpl_…) and base templates (base_…)."
  def get_template(client, id) do
    Client.request(client, "GET", "/api/templates/#{URI.encode_www_form(id)}")
  end

  @doc "Create a template. Pass `baseId` to clone a base template into your own, or provide name/subject/html/text/theme directly."
  def create_template(client, body) do
    Client.request(client, "POST", "/api/templates", body)
  end

  @doc "List your domains, each with its webhook URL."
  def list_domains(client) do
    Client.request(client, "GET", "/api/domains")
  end

  @doc "Add a domain. Returns the domain + DNS records."
  def create_domain(client, body) do
    Client.request(client, "POST", "/api/domains", body)
  end

  @doc "Get one domain with DNS records + webhook."
  def get_domain(client, id) do
    Client.request(client, "GET", "/api/domains/#{URI.encode_www_form(id)}")
  end

  @doc "Remove a domain."
  def delete_domain(client, id) do
    Client.request(client, "DELETE", "/api/domains/#{URI.encode_www_form(id)}")
  end

  @doc "Check DNS and update status."
  def verify_domain(client, id) do
    Client.request(client, "POST", "/api/domains/#{URI.encode_www_form(id)}/verify")
  end

  @doc "Set or replace the domain's catch-all webhook."
  def set_webhook(client, id, body) do
    Client.request(client, "PUT", "/api/domains/#{URI.encode_www_form(id)}/webhook", body)
  end

  @doc "Remove the domain's webhook."
  def delete_webhook(client, id) do
    Client.request(client, "DELETE", "/api/domains/#{URI.encode_www_form(id)}/webhook")
  end

  @doc "Send a signed test event to the domain's webhook."
  def test_webhook(client, id) do
    Client.request(client, "POST", "/api/domains/#{URI.encode_www_form(id)}/webhook/test")
  end

  @doc "Check whether a domain is available to register, and at what price. Read-only — no charge."
  def check_domain_availability(client, domain) do
    Client.request(client, "GET", "/api/domains/register/check?domain=#{URI.encode_www_form(domain)}")
  end

  @doc "Register (buy) a domain on the customer's behalf; provisions mail DNS and adds it to the account in one call. Charges the registrar."
  def register_domain(client, body) do
    Client.request(client, "POST", "/api/domains/register", body)
  end

  @doc "List inbound routing rules."
  def list_routes(client) do
    Client.request(client, "GET", "/api/routes")
  end

  @doc "Create a route (match, action, destination)."
  def create_route(client, body) do
    Client.request(client, "POST", "/api/routes", body)
  end

  @doc "Delete an inbound routing rule by id. Pair with createRoute to register and tear down a webhook destination — e.g. an automation platform subscribing on enable and cleaning up on disable."
  def delete_route(client, id) do
    Client.request(client, "DELETE", "/api/routes/#{URI.encode_www_form(id)}")
  end

  @doc "Send a message to one of your inbox agents and get its reply. Defaults to the account's default agent; pass `routeId` or `address` to target a specific agent, or `model` to override the model. This is separate from inbound routing — it does not match or override routes."
  def agent(client, message) do
    Client.request(client, "POST", "/v1/agent", message)
  end

  @doc "Route a message to one of your registered routes (by `routeId` or `address`), running that route's action — agent, webhook, or forward. The route must already exist on your account; arbitrary destinations are not allowed."
  def route(client, message) do
    Client.request(client, "POST", "/v1/route", message)
  end

  @doc "List stored messages, newest first. Optionally filter with `search` (matches sender, recipient, or subject) and page with `before` (a `received_at` cursor) and `limit`; omit all for the default newest 100. Response is a bare array — paginate by passing the last row's `received_at` as the next `before`."
  def list_messages(client, opts \\ []) do
    Client.request(client, "GET", "/api/messages" <> Client.page_query(opts))
  end

  @doc "Get a message with deliveries + attachments."
  def get_message(client, id) do
    Client.request(client, "GET", "/api/messages/#{URI.encode_www_form(id)}")
  end

  @doc "Re-deliver a stored message to its webhook."
  def retry_delivery(client, id) do
    Client.request(client, "POST", "/api/deliveries/#{URI.encode_www_form(id)}/retry")
  end

  @doc "List your contact lists (static, curated broadcast audiences), each with its member count."
  def list_lists(client) do
    Client.request(client, "GET", "/api/lists")
  end

  @doc "Create a contact list. Returns the list with its id (lst_…); add contacts with addListContacts."
  def create_list(client, body) do
    Client.request(client, "POST", "/api/lists", body)
  end

  @doc "Get one contact list with its member count."
  def get_list(client, id) do
    Client.request(client, "GET", "/api/lists/#{URI.encode_www_form(id)}")
  end

  @doc "Rename a contact list."
  def update_list(client, id, body) do
    Client.request(client, "PATCH", "/api/lists/#{URI.encode_www_form(id)}", body)
  end

  @doc "Delete a contact list. The list is removed; the contacts themselves are kept."
  def delete_list(client, id) do
    Client.request(client, "DELETE", "/api/lists/#{URI.encode_www_form(id)}")
  end

  @doc "List the contacts that are members of a list, newest first. Optionally page with `before` (a `last_seen_at`/`created_at` cursor) and `limit`. Response is a bare array — paginate by passing the last row's `last_seen_at` (or `created_at`) as the next `before`."
  def list_list_contacts(client, id, opts \\ []) do
    Client.request(client, "GET", "/api/lists/#{URI.encode_www_form(id)}/contacts" <> Client.page_query(opts))
  end

  @doc "Add contacts (by id, ctr_…) to a list. Returns how many were newly added; contacts already on the list are ignored."
  def add_list_contacts(client, id, body) do
    Client.request(client, "POST", "/api/lists/#{URI.encode_www_form(id)}/contacts", body)
  end

  @doc "Remove one contact from a list (the contact itself is kept)."
  def remove_list_contact(client, id, contact_id) do
    Client.request(client, "DELETE", "/api/lists/#{URI.encode_www_form(id)}/contacts/#{URI.encode_www_form(contact_id)}")
  end

  @doc "List your broadcasts (one-to-many sends) with status and send stats."
  def list_broadcasts(client) do
    Client.request(client, "GET", "/api/broadcasts")
  end

  @doc "Create a broadcast draft. `from` is required; set `audience` to { type: \"all\" } or { type: \"list\", id: \"lst_…\" }. Returns the broadcast with its id (bct_…). Send it with sendBroadcast."
  def create_broadcast(client, body) do
    Client.request(client, "POST", "/api/broadcasts", body)
  end

  @doc "Get one broadcast with its status and recipient summary."
  def get_broadcast(client, id) do
    Client.request(client, "GET", "/api/broadcasts/#{URI.encode_www_form(id)}")
  end

  @doc "Edit a draft broadcast (any of from/subject/audience/html/… ). Drafts only."
  def update_broadcast(client, id, body) do
    Client.request(client, "PATCH", "/api/broadcasts/#{URI.encode_www_form(id)}", body)
  end

  @doc "Delete a broadcast draft."
  def delete_broadcast(client, id) do
    Client.request(client, "DELETE", "/api/broadcasts/#{URI.encode_www_form(id)}")
  end

  @doc "Send a broadcast now, or pass an ISO 8601 `scheduledAt` to schedule it. A one-click unsubscribe is always added. Returns the status and resolved audience count."
  def send_broadcast(client, id, body) do
    Client.request(client, "POST", "/api/broadcasts/#{URI.encode_www_form(id)}/send", body)
  end

  @doc "Semantic search over the MailKite documentation — returns the most relevant doc sections for a natural-language query (hybrid vector + keyword search over https://mailkite.dev/docs). Public; no authentication required."
  def semantic_search(client, query) do
    Client.request(client, "GET", "/v1/docs/search?query=#{URI.encode_www_form(query)}")
  end

end
