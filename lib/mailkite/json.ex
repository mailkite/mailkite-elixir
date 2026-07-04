defmodule MailKite.JSON do
  @moduledoc """
  Thin internal JSON shim so the rest of the SDK never has to care which encoder
  backs it. On Elixir 1.18+ this delegates to the standard-library `JSON` module
  (zero dependencies, matching the SDK family's zero-dependency ethos); on older
  Elixir it delegates to `Jason`.
  """

  @backend if Code.ensure_loaded?(JSON), do: JSON, else: Jason

  @doc "Encode a term to a JSON string, raising on error."
  def encode!(term), do: @backend.encode!(term)

  @doc "Decode a JSON string, returning `{:ok, term}` or `{:error, reason}`."
  def decode(binary), do: @backend.decode(binary)

  @doc "Decode a JSON string, raising on error."
  def decode!(binary), do: @backend.decode!(binary)
end
