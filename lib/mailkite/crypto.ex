defmodule MailKite.Crypto do
  @moduledoc """
  At-rest encryption, byte-compatible with MailKite's WebCrypto envelope and every
  other MailKite SDK, so a value encrypted in one language decrypts in another.

  A hybrid scheme: a fresh AES-256-GCM content key encrypts the data and is then
  wrapped with RSA-OAEP (SHA-256). The serialized envelope is a compact JSON string
  with base64 fields `{v, keyAlg:"RSA-OAEP-256", fp, enc:"A256GCM", iv, wrappedKey,
  ciphertext}`, where `fp` is the lowercase hex SHA-256 of the SPKI DER. Local only.
  """

  alias MailKite.JSON

  @oaep_opts [
    {:rsa_padding, :rsa_pkcs1_oaep_padding},
    {:rsa_oaep_md, :sha256},
    {:rsa_mgf1_md, :sha256}
  ]

  @doc """
  Encrypt a UTF-8 `plaintext` to an RSA public key (SPKI PEM), returning the
  at-rest envelope serialized as a compact JSON string.
  """
  @spec encrypt(String.t(), String.t()) :: String.t()
  def encrypt(plaintext, public_key_pem) do
    [{:SubjectPublicKeyInfo, der, _} = entry] = :public_key.pem_decode(public_key_pem)
    public_key = :public_key.pem_entry_decode(entry)

    fp = :crypto.hash(:sha256, der) |> Base.encode16(case: :lower)

    raw_key = :crypto.strong_rand_bytes(32)
    iv = :crypto.strong_rand_bytes(12)

    # crypto returns {ciphertext, tag}; store ciphertext||tag to match WebCrypto.
    {ciphertext, tag} =
      :crypto.crypto_one_time_aead(:aes_256_gcm, raw_key, iv, plaintext, <<>>, true)

    wrapped_key = :public_key.encrypt_public(raw_key, public_key, @oaep_opts)

    envelope = %{
      "v" => 1,
      "keyAlg" => "RSA-OAEP-256",
      "fp" => fp,
      "enc" => "A256GCM",
      "iv" => Base.encode64(iv),
      "wrappedKey" => Base.encode64(wrapped_key),
      "ciphertext" => Base.encode64(ciphertext <> tag)
    }

    JSON.encode!(envelope)
  end

  @doc """
  Decrypt a MailKite at-rest envelope (JSON string) with an RSA private key
  (PKCS#8 PEM), returning `{:ok, plaintext}` or `{:error, reason}`.
  """
  @spec decrypt(String.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def decrypt(envelope_json, private_key_pem) do
    with {:ok, envelope} <- JSON.decode(envelope_json),
         {:ok, private_key} <- decode_private_key(private_key_pem),
         {:ok, wrapped_key} <- b64(envelope["wrappedKey"], "wrappedKey"),
         {:ok, iv} <- b64(envelope["iv"], "iv"),
         {:ok, blob} <- b64(envelope["ciphertext"], "ciphertext") do
      tag_len = 16
      ct_len = byte_size(blob) - tag_len
      ciphertext = binary_part(blob, 0, ct_len)
      tag = binary_part(blob, ct_len, tag_len)

      raw_key = :public_key.decrypt_private(wrapped_key, private_key, @oaep_opts)

      case :crypto.crypto_one_time_aead(:aes_256_gcm, raw_key, iv, ciphertext, <<>>, tag, false) do
        :error -> {:error, :decrypt_failed}
        plaintext when is_binary(plaintext) -> {:ok, plaintext}
      end
    else
      {:error, _} = err -> err
      other -> {:error, other}
    end
  rescue
    e -> {:error, e}
  end

  defp decode_private_key(pem) do
    case :public_key.pem_decode(pem) do
      [entry | _] -> {:ok, :public_key.pem_entry_decode(entry)}
      [] -> {:error, :bad_private_key_pem}
    end
  end

  defp b64(value, _field) when is_binary(value) do
    case Base.decode64(value) do
      {:ok, bin} -> {:ok, bin}
      :error -> {:error, :bad_base64}
    end
  end

  defp b64(_value, field), do: {:error, {:missing_field, field}}
end
