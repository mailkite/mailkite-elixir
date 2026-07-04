defmodule MailKite.Webhook do
  @moduledoc """
  Verify inbound webhook signatures and build control-mode reply bodies.

  Everything here is local — no network call. `verify_webhook/4` is an HMAC-SHA256
  check over the raw request body; the `reply_*` helpers return the exact JSON
  strings a webhook handler returns to acknowledge or control an event.
  """

  # Reject webhook events older than this (ms) to block replays. Pass 0 to
  # verify_webhook/4 to disable the freshness check.
  @default_tolerance_ms 5 * 60 * 1000

  @doc """
  Report whether `signature` (the `x-mailkite-signature` header, `t=…,v1=…`) is
  valid for `payload` (the raw, unparsed request body) under `secret`.

  Rejects events older than `tolerance_ms` milliseconds (default 5 minutes) to
  block replays; pass `0` to disable the freshness check. Uses a constant-time
  comparison.
  """
  @spec verify_webhook(String.t() | nil, String.t(), String.t(), integer()) :: boolean()
  def verify_webhook(signature, payload, secret, tolerance_ms \\ @default_tolerance_ms)

  def verify_webhook(signature, payload, secret, tolerance_ms)
      when is_binary(signature) and signature != "" do
    parts = parse_signature(signature)
    t = parts["t"]
    v1 = parts["v1"]

    with true <- is_binary(t) and is_binary(v1),
         {ts, ""} <- Integer.parse(t),
         true <- within_tolerance?(ts, tolerance_ms) do
      expected =
        :crypto.mac(:hmac, :sha256, secret, t <> "." <> payload)
        |> Base.encode16(case: :lower)

      constant_time_equal?(expected, v1)
    else
      _ -> false
    end
  end

  def verify_webhook(_signature, _payload, _secret, _tolerance_ms), do: false

  # --- Reply helpers ---------------------------------------------------------

  @doc ~S|Acknowledge an event: the JSON string `{"status":"ok"}`.|
  @spec reply_ok() :: String.t()
  def reply_ok, do: ~s({"status":"ok"})

  @doc ~S|Tell MailKite to mark the message as spam: `{"status":"spam"}`.|
  @spec reply_spam() :: String.t()
  def reply_spam, do: ~s({"status":"spam"})

  @doc ~S|Tell MailKite to drop (discard) the message: `{"status":"drop"}`.|
  @spec reply_drop() :: String.t()
  def reply_drop, do: ~s({"status":"drop"})

  @doc ~S|Tell MailKite to block the sender: `{"status":"ok","actions":[{"type":"block-sender"}]}`.|
  @spec reply_block_sender() :: String.t()
  def reply_block_sender, do: ~s({"status":"ok","actions":[{"type":"block-sender"}]})

  # --- Internals -------------------------------------------------------------

  defp parse_signature(signature) do
    signature
    |> String.split(",")
    |> Enum.reduce(%{}, fn seg, acc ->
      case String.split(seg, "=", parts: 2) do
        [k, v] -> Map.put(acc, String.trim(k), String.trim(v))
        _ -> acc
      end
    end)
  end

  defp within_tolerance?(_ts, tolerance_ms) when tolerance_ms <= 0, do: true

  defp within_tolerance?(ts, tolerance_ms) do
    diff = abs(System.system_time(:millisecond) - ts)
    diff <= tolerance_ms
  end

  defp constant_time_equal?(a, b) when byte_size(a) == byte_size(b) do
    :crypto.hash_equals(a, b)
  rescue
    # hash_equals is available on modern OTP; fall back to a manual constant-time
    # comparison if the function is missing.
    UndefinedFunctionError -> manual_constant_time_equal(a, b)
  end

  defp constant_time_equal?(_a, _b), do: false

  defp manual_constant_time_equal(a, b) do
    :crypto.exor(a, b) == :binary.copy(<<0>>, byte_size(a))
  end
end
