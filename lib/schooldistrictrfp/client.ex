defmodule SchoolDistrictRfp.Client do
  @moduledoc """
  Connection settings and the HTTP layer. Build one with `SchoolDistrictRfp.new/1` and
  pass it to the endpoint functions in `SchoolDistrictRfp`.

  The struct holds the API key; its `Inspect` implementation hides it, so a client in a
  GenServer state or a crash report never prints the key.
  """

  alias SchoolDistrictRfp.{Error, KeyFormatError, Page, Rate}

  @version "1.0.0"
  @default_base_url "https://www.schooldistrictrfp.com/api/v1"
  @key_env "SCHOOLDISTRICTRFP_API_KEY"
  @key_pattern ~r/\Asdr_[A-Za-z0-9_]{20,80}\z/
  @retry_cap 60
  @retry_default 2

  @enforce_keys [:api_key]
  defstruct api_key: nil,
            base_url: @default_base_url,
            timeout: 30_000,
            user_agent:
              "schooldistrictrfp-elixir/#{@version} (+https://www.schooldistrictrfp.com/api/)",
            max_retries: 2,
            req_options: []

  @type t :: %__MODULE__{
          api_key: String.t(),
          base_url: String.t(),
          timeout: pos_integer(),
          user_agent: String.t(),
          max_retries: non_neg_integer(),
          req_options: keyword()
        }

  @doc """
  Builds a client. See `SchoolDistrictRfp.new/1` for the options.

  Raises `SchoolDistrictRfp.KeyFormatError` before any request when the key is missing
  or malformed.
  """
  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    key =
      [
        Keyword.get(opts, :api_key),
        System.get_env(@key_env),
        Application.get_env(:schooldistrictrfp, :api_key)
      ]
      |> Enum.map(&(&1 |> to_string() |> String.trim()))
      |> Enum.find("", &(&1 != ""))

    cond do
      key == "" ->
        raise KeyFormatError, message: "no API key: pass :api_key or set #{@key_env}"

      not Regex.match?(@key_pattern, key) ->
        raise KeyFormatError,
          message:
            "the API key does not look like sdr_ followed by 20 to 80 letters, digits or underscores"

      true ->
        %__MODULE__{
          api_key: key,
          base_url:
            opts |> Keyword.get(:base_url, @default_base_url) |> String.trim_trailing("/"),
          timeout: Keyword.get(opts, :timeout, 30_000),
          user_agent: Keyword.get(opts, :user_agent, struct(__MODULE__, api_key: "").user_agent),
          max_retries: max(Keyword.get(opts, :max_retries, 2), 0),
          req_options: Keyword.get(opts, :req_options, [])
        }
    end
  end

  # ------------------------------------------------------------------ requests

  @doc false
  @spec get_json(t(), String.t(), map() | keyword() | nil) ::
          {:ok, map(), Rate.t()} | {:error, Exception.t()}
  def get_json(client, path, params) do
    with {:ok, resp} <- send_get(client, url(client, path, params)),
         {:ok, body} <- decode(resp) do
      {:ok, body, Rate.from_headers(resp.headers)}
    end
  end

  @doc false
  def get_page(client, path, params) do
    with {:ok, body, rate} <- get_json(client, path, params) do
      {:ok,
       %Page{
         data: List.wrap(body["data"]),
         meta: body["meta"] || %{},
         links: body["links"] || %{},
         rate: rate
       }}
    end
  end

  @doc false
  def get_record(client, path, params \\ nil) do
    with {:ok, body, _rate} <- get_json(client, path, params) do
      case body do
        %{"data" => %{} = data} -> {:ok, data}
        other -> {:ok, other}
      end
    end
  end

  @doc false
  def get_text(client, path, params) do
    with {:ok, resp} <- send_get(client, url(client, path, params)) do
      {:ok, to_text(resp.body), resp}
    end
  end

  @doc false
  def get_text_url(client, full_url) do
    with {:ok, local} <- localize(client, full_url),
         {:ok, resp} <- send_get(client, local) do
      {:ok, to_text(resp.body), resp}
    end
  end

  defp send_get(client, url, attempt \\ 0) do
    opts =
      Keyword.merge(
        [
          method: :get,
          url: url,
          headers: [
            {"x-api-key", client.api_key},
            {"user-agent", client.user_agent},
            {"accept", "application/json, text/csv"}
          ],
          receive_timeout: client.timeout,
          retry: false,
          decode_body: false
        ],
        client.req_options
      )

    case Req.request(opts) do
      {:ok, %Req.Response{status: status} = resp} when status in 200..299 ->
        {:ok, resp}

      {:ok, %Req.Response{} = resp} ->
        body = decode_error_body(resp.body)
        retry_after = parse_retry_after(Rate.header(resp.headers, "retry-after"))
        error = Error.from_response(resp.status, body, retry_after)

        error = %{
          error
          | request_id: error.request_id || Rate.header(resp.headers, "x-request-id")
        }

        if retryable?(error) and attempt < client.max_retries do
          wait = min(retry_after || @retry_default, @retry_cap)
          if wait > 0, do: Process.sleep(wait * 1000)
          send_get(client, url, attempt + 1)
        else
          {:error, error}
        end

      {:error, exception} ->
        {:error,
         %Error{
           status: nil,
           code: "network_error",
           message: "request to #{strip_query(url)} failed: #{Exception.message(exception)}"
         }}
    end
  end

  defp retryable?(%SchoolDistrictRfp.RateLimitError{code: "rate_limited"}), do: true
  defp retryable?(%{status: 503}), do: true
  defp retryable?(_), do: false

  defp parse_retry_after(nil), do: nil

  defp parse_retry_after(v) do
    case Integer.parse(String.trim(v)) do
      {n, _} when n >= 0 -> n
      _ -> nil
    end
  end

  defp decode(%Req.Response{body: body}) when is_map(body) or is_list(body), do: {:ok, body}

  defp decode(%Req.Response{body: body, headers: headers}) do
    case Jason.decode(to_text(body)) do
      {:ok, decoded} ->
        {:ok, decoded}

      {:error, _} ->
        {:error,
         %Error{
           status: 200,
           code: "invalid_response",
           message: "response is not valid JSON",
           request_id: Rate.header(headers, "x-request-id")
         }}
    end
  end

  defp decode_error_body(body) when is_map(body), do: body

  defp decode_error_body(body) do
    case Jason.decode(to_text(body)) do
      {:ok, decoded} -> decoded
      _ -> %{}
    end
  end

  defp to_text(nil), do: ""
  defp to_text(body) when is_binary(body), do: body
  defp to_text(body), do: IO.iodata_to_binary(body)

  # ------------------------------------------------------------------ URLs

  @doc false
  def url(client, path, params) do
    path = if String.starts_with?(path, "/"), do: path, else: "/" <> path

    case encode_query(params) do
      "" -> client.base_url <> path
      qs -> client.base_url <> path <> "?" <> qs
    end
  end

  @doc """
  Builds a query string: nil values dropped, booleans as `true`/`false`, lists joined
  with commas, `Date` as YYYY-MM-DD.
  """
  @spec encode_query(map() | keyword() | nil) :: String.t()
  def encode_query(nil), do: ""

  def encode_query(params) do
    params
    |> Enum.map(fn {k, v} -> {to_string(k), value(v)} end)
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
    |> Enum.map_join("&", fn {k, v} -> escape(k) <> "=" <> escape(v) end)
  end

  defp value(nil), do: nil
  defp value(true), do: "true"
  defp value(false), do: "false"

  defp value(list) when is_list(list) do
    case list |> Enum.map(&value/1) |> Enum.reject(&is_nil/1) do
      [] -> nil
      parts -> Enum.join(parts, ",")
    end
  end

  defp value(%Date{} = d), do: Date.to_iso8601(d)
  defp value(f) when is_float(f) and f == trunc(f), do: f |> trunc() |> Integer.to_string()
  defp value(v) when is_atom(v), do: Atom.to_string(v)
  defp value(v), do: to_string(v)

  defp escape(s), do: URI.encode(s, &(URI.char_unreserved?(&1) or &1 == ?,))

  @doc "URL-escapes one path segment (ids and NCES leaids)."
  @spec segment(String.t() | integer()) :: String.t()
  def segment(id) do
    id = id |> to_string() |> String.trim()
    if id == "", do: raise(ArgumentError, "id is empty")
    URI.encode(id, &URI.char_unreserved?/1)
  end

  defp localize(client, next) do
    cond do
      String.starts_with?(next, client.base_url) ->
        {:ok, next}

      match?([_, _], String.split(next, "/api/v1", parts: 2)) ->
        [_, rest] = String.split(next, "/api/v1", parts: 2)
        {:ok, client.base_url <> rest}

      true ->
        {:error, %Error{code: "invalid_response", message: "next link is outside the API root"}}
    end
  end

  defp strip_query(url), do: url |> String.split("?", parts: 2) |> hd()

  defimpl Inspect do
    def inspect(client, _opts) do
      "#SchoolDistrictRfp.Client<base_url: #{client.base_url}, api_key: sdr_***>"
    end
  end
end
