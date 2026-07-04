defmodule MailKite.Error do
  @moduledoc """
  Raised/returned for any non-2xx MailKite API response.

  - `:status` — the HTTP status code.
  - `:message` — the API's `error` field when present, otherwise `"HTTP <status>"`.
  - `:body` — the parsed response body (any JSON value), for inspection.

  `MailKite.Client.request/4` returns `{:error, %MailKite.Error{}}`; the struct is
  also an exception, so you may `raise` it when you prefer exception-style flow.
  """

  defexception [:status, :message, :body]

  @type t :: %__MODULE__{
          status: non_neg_integer() | nil,
          message: String.t() | nil,
          body: any()
        }

  @impl true
  def message(%__MODULE__{message: msg}) when is_binary(msg), do: msg
  def message(%__MODULE__{status: status}), do: "HTTP #{status}"
end
