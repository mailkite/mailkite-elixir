defmodule MailKite.Client do
  @moduledoc """
  The MailKite API client.

  A client is a plain struct holding a Bearer credential and the API base URL.
  Build one with `new/1` or `new/2` and pass it to the functions in
  `MailKite.Methods` (or call `request/4` directly).

      mk = MailKite.Client.new(System.get_env("MAILKITE_API_KEY"))
      {:ok, res} = MailKite.Methods.send(mk, %{
        "from" => "hello@app.mailkite.dev",
        "to" => "ada@example.com",
        "subject" => "Hi",
        "text" => "It works."
      })

  The credential is always a Bearer token, so an OAuth access token works anywhere
  an API key (`mk_live_…`) does. For short-lived OAuth tokens, pass a `:get_token`
  zero-arity function — it is called before every request to fetch a fresh token.
  """

  alias MailKite.{Error, JSON}

  @default_base_url "https://api.mailkite.dev"

  @typedoc "A MailKite API client."
  @type t :: %__MODULE__{
          token: String.t() | nil,
          get_token: (-> String.t()) | nil,
          base_url: String.t()
        }

  defstruct token: nil, get_token: nil, base_url: @default_base_url

  # --- Construction ----------------------------------------------------------

  @doc """
  Build a client.

  Accepts either a Bearer credential string (an API key `mk_live_…` or an OAuth
  access token), or a keyword list / map with:

    * `:access_token` — a static OAuth access token (alias for the token arg).
    * `:get_token` — a zero-arity function called before each request to fetch a
      fresh Bearer token (use with short-lived OAuth access tokens).
    * `:base_url` — override the API base URL (default `#{@default_base_url}`).
  """
  @spec new(String.t() | keyword() | map()) :: t()
  def new(token) when is_binary(token), do: new(token, @default_base_url)

  def new(opts) when is_list(opts) or is_map(opts) do
    %__MODULE__{
      token: mget(opts, :access_token),
      get_token: mget(opts, :get_token),
      base_url: trim_base(mget(opts, :base_url) || @default_base_url)
    }
  end

  @doc "Build a client from a token and a custom base URL."
  @spec new(String.t(), String.t()) :: t()
  def new(token, base_url) when is_binary(token) do
    %__MODULE__{token: token, base_url: trim_base(base_url)}
  end

  defp trim_base(url) when is_binary(url), do: String.trim_trailing(url, "/")

  # --- Requests --------------------------------------------------------------

  @doc """
  The low-level request. Every function in `MailKite.Methods` is a one-liner on
  top of it. Returns `{:ok, value}` for a 2xx response (the parsed JSON body, or
  `nil` when empty) or `{:error, %MailKite.Error{}}` otherwise.
  """
  @spec request(t(), String.t(), String.t(), any()) :: {:ok, any()} | {:error, Error.t()}
  def request(client, method, path, body \\ nil) do
    ensure_started()
    m = method |> String.downcase() |> String.to_atom()
    url = String.to_charlist(client.base_url <> path)

    with {:ok, tok} <- resolve_token(client) do
      headers = [{~c"authorization", String.to_charlist("Bearer " <> tok)}]

      req =
        cond do
          body != nil ->
            {url, headers, ~c"application/json", JSON.encode!(body)}

          m in [:post, :put, :patch] ->
            {url, headers, ~c"application/json", ""}

          true ->
            {url, headers}
        end

      case :httpc.request(m, req, http_options(client), body_format: :binary) do
        {:ok, {{_v, status, _reason}, _resp_headers, resp_body}} ->
          handle_response(status, resp_body)

        {:error, reason} ->
          {:error, %Error{status: 0, message: transport_message(reason), body: nil}}
      end
    end
  end

  @doc """
  Build the pagination query string for a list endpoint from a keyword list of
  `:before` / `:limit` / `:search` options. Returns `""` when none are set, or
  `"?before=…&limit=…&search=…"` (URL-encoded, only the keys that are set).
  """
  @spec page_query(keyword() | map()) :: String.t()
  def page_query(opts) when is_list(opts) or is_map(opts) do
    params =
      for key <- [:before, :limit, :search],
          (v = mget(opts, key)) != nil,
          do: {Atom.to_string(key), to_string(v)}

    case params do
      [] -> ""
      _ -> "?" <> URI.encode_query(params)
    end
  end

  def page_query(_), do: ""

  # --- Attachments -----------------------------------------------------------

  @doc """
  Upload a file and get back a secure, time-limited URL to reference as a `send/2`
  attachment (`%{"filename" => …, "url" => …}`) instead of base64-inlining large
  files on every send.

  Provide the file ONE of four ways (checked in this order):

    * `"url"` — MailKite fetches and re-hosts the file (JSON body).
    * `"bytes"` — raw binary uploaded directly.
    * `"path"` — a local file path, read off disk and uploaded as raw binary.
    * `"content"` — base64 content (JSON body).

  Optional `"filename"`, `"contentType"`, and `"retentionDays"` apply to all modes.
  Keys may be strings or atoms.
  """
  @spec upload_attachment(t(), map()) :: {:ok, any()} | {:error, Error.t()}
  def upload_attachment(client, file) when is_map(file) do
    url = mget(file, :url)
    content = mget(file, :content)
    filename = mget(file, :filename)
    content_type = mget(file, :contentType)
    retention = mget(file, :retentionDays)
    path = mget(file, :path)
    bytes = mget(file, :bytes)

    cond do
      # 1. URL → JSON body.
      is_binary(url) and url != "" ->
        request(client, "POST", "/v1/attachments", compact(%{
          "url" => url,
          "filename" => filename,
          "contentType" => content_type,
          "retentionDays" => retention
        }))

      # 2. Bytes / 3. Path → raw binary upload.
      present?(bytes) or (is_binary(path) and path != "") ->
        {data, fname, ctype} =
          if is_binary(path) and path != "" do
            {
              File.read!(path),
              filename || Path.basename(path),
              content_type || guess_content_type(path)
            }
          else
            {to_binary(bytes), filename, content_type}
          end

        ctype = ctype || guess_content_type(fname || "")
        request_binary(client, "/v1/attachments", data, fname, ctype, retention)

      # 4. Content (base64) → JSON body.
      is_binary(content) and content != "" ->
        request(client, "POST", "/v1/attachments", compact(%{
          "content" => content,
          "filename" => filename,
          "contentType" => content_type,
          "retentionDays" => retention
        }))

      true ->
        raise ArgumentError,
              "mailkite: upload_attachment needs one of :url, :bytes, :path, or :content"
    end
  end

  # Passthrough for any other shape (legacy): send straight out as JSON.
  def upload_attachment(client, file) do
    request(client, "POST", "/v1/attachments", file)
  end

  @doc false
  # POST raw file bytes (not JSON, not multipart) to `path`, with filename and
  # retentionDays as query params and `content_type` as the Content-Type header.
  @spec request_binary(t(), String.t(), binary(), String.t() | nil, String.t() | nil, any()) ::
          {:ok, any()} | {:error, Error.t()}
  def request_binary(client, path, data, filename, content_type, retention_days) do
    ensure_started()
    content_type = if present?(content_type), do: content_type, else: "application/octet-stream"

    query =
      [
        {"filename", if(present?(filename), do: filename)},
        {"retentionDays", if(present?(retention_days) and retention_days != 0, do: to_string(retention_days))}
      ]
      |> Enum.filter(fn {_k, v} -> v != nil end)

    suffix = if query == [], do: "", else: "?" <> URI.encode_query(query)
    url = String.to_charlist(client.base_url <> path <> suffix)

    with {:ok, tok} <- resolve_token(client) do
      headers = [{~c"authorization", String.to_charlist("Bearer " <> tok)}]
      req = {url, headers, String.to_charlist(content_type), data}

      case :httpc.request(:post, req, http_options(client), body_format: :binary) do
        {:ok, {{_v, status, _reason}, _resp_headers, resp_body}} ->
          handle_response(status, resp_body)

        {:error, reason} ->
          {:error, %Error{status: 0, message: transport_message(reason), body: nil}}
      end
    end
  end

  # --- Internals -------------------------------------------------------------

  defp resolve_token(%__MODULE__{get_token: f}) when is_function(f, 0) do
    {:ok, f.()}
  end

  defp resolve_token(%__MODULE__{token: tok}) when is_binary(tok), do: {:ok, tok}
  defp resolve_token(%__MODULE__{}), do: {:ok, ""}

  defp handle_response(status, resp_body) do
    data =
      if is_binary(resp_body) and byte_size(resp_body) > 0 do
        case JSON.decode(resp_body) do
          {:ok, decoded} -> decoded
          _ -> nil
        end
      else
        nil
      end

    if status >= 200 and status < 300 do
      {:ok, data}
    else
      message =
        case data do
          %{"error" => e} when is_binary(e) -> e
          _ -> "HTTP #{status}"
        end

      {:error, %Error{status: status, message: message, body: data}}
    end
  end

  defp http_options(%__MODULE__{base_url: base}) do
    if String.starts_with?(base, "https") do
      [ssl: ssl_options()]
    else
      []
    end
  end

  defp ssl_options do
    [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      depth: 3,
      customize_hostname_check: [
        match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
      ]
    ]
  end

  defp ensure_started do
    _ = :inets.start()
    _ = :ssl.start()
    :ok
  end

  defp transport_message(reason), do: "mailkite: request failed: #{inspect(reason)}"

  # Fetch a value by atom OR string key from a map or keyword list.
  defp mget(source, key) when is_atom(key) do
    cond do
      is_map(source) ->
        case Map.fetch(source, key) do
          {:ok, v} -> v
          :error -> Map.get(source, Atom.to_string(key))
        end

      is_list(source) ->
        Keyword.get(source, key) || string_key_list_get(source, Atom.to_string(key))

      true ->
        nil
    end
  end

  defp string_key_list_get(list, str_key) do
    Enum.find_value(list, fn
      {k, v} when is_binary(k) -> if k == str_key, do: v
      _ -> nil
    end)
  end

  defp present?(nil), do: false
  defp present?(""), do: false
  defp present?(_), do: true

  defp to_binary(b) when is_binary(b), do: b
  defp to_binary(b) when is_list(b), do: :erlang.iolist_to_binary(b)

  # Drop nil / "" / 0 values so JSON bodies match the Go SDK's `omitempty`.
  defp compact(map) do
    map
    |> Enum.reject(fn {_k, v} -> v == nil or v == "" or v == 0 end)
    |> Map.new()
  end

  @ext_content_types %{
    "pdf" => "application/pdf",
    "png" => "image/png",
    "jpg" => "image/jpeg",
    "jpeg" => "image/jpeg",
    "gif" => "image/gif",
    "webp" => "image/webp",
    "svg" => "image/svg+xml",
    "csv" => "text/csv",
    "txt" => "text/plain",
    "html" => "text/html",
    "json" => "application/json",
    "zip" => "application/zip",
    "doc" => "application/msword",
    "docx" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    "xls" => "application/vnd.ms-excel",
    "xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "ics" => "text/calendar",
    "ical" => "text/calendar"
  }

  defp guess_content_type(name) do
    ext =
      name
      |> Path.extname()
      |> String.trim_leading(".")
      |> String.downcase()

    Map.get(@ext_content_types, ext, "application/octet-stream")
  end
end
