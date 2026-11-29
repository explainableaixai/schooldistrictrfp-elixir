defmodule SchoolDistrictRfp.Error do
  @moduledoc """
  Base error. Network failures, unreadable responses and any status without a more
  specific module use this struct; the specific modules below share its fields.

  | module                                 | when                                   |
  |----------------------------------------|----------------------------------------|
  | `SchoolDistrictRfp.AuthenticationError` | 401 and 403                            |
  | `SchoolDistrictRfp.InvalidRequestError` | 400 and 405                            |
  | `SchoolDistrictRfp.NotFoundError`       | 404                                    |
  | `SchoolDistrictRfp.RateLimitError`      | 429 (has `:retry_after`)               |
  | `SchoolDistrictRfp.ServerError`         | 5xx                                    |
  | `SchoolDistrictRfp.KeyFormatError`      | bad or missing key, before any request |

  Use `SchoolDistrictRfp.Error.error?/1` to match any of them. Messages never contain
  the API key.
  """
  defexception status: nil, code: nil, message: nil, request_id: nil, param: nil

  @modules [
    SchoolDistrictRfp.Error,
    SchoolDistrictRfp.AuthenticationError,
    SchoolDistrictRfp.InvalidRequestError,
    SchoolDistrictRfp.NotFoundError,
    SchoolDistrictRfp.RateLimitError,
    SchoolDistrictRfp.ServerError,
    SchoolDistrictRfp.KeyFormatError
  ]

  @doc "True for any exception raised or returned by this library."
  @spec error?(term()) :: boolean()
  def error?(%{__struct__: mod}) when mod in @modules, do: true
  def error?(_), do: false

  @doc false
  def from_response(status, body, retry_after) do
    err =
      case body do
        %{"error" => %{} = e} -> e
        _ -> %{}
      end

    fields = [
      status: status,
      code: err["code"] || "http_#{status}",
      message: err["message"] || "HTTP #{status}",
      request_id: err["request_id"],
      param: err["param"]
    ]

    cond do
      status in [401, 403] ->
        struct(SchoolDistrictRfp.AuthenticationError, fields)

      status in [400, 405] ->
        struct(SchoolDistrictRfp.InvalidRequestError, fields)

      status == 404 ->
        struct(SchoolDistrictRfp.NotFoundError, fields)

      status == 429 ->
        struct(SchoolDistrictRfp.RateLimitError, [retry_after: retry_after] ++ fields)

      status >= 500 ->
        struct(SchoolDistrictRfp.ServerError, fields)

      true ->
        struct(SchoolDistrictRfp.Error, fields)
    end
  end
end

defmodule SchoolDistrictRfp.AuthenticationError do
  @moduledoc "401 or 403: key missing, unknown, revoked or expired."
  defexception status: nil, code: nil, message: nil, request_id: nil, param: nil
end

defmodule SchoolDistrictRfp.InvalidRequestError do
  @moduledoc "400 or 405: invalid, unknown or missing parameter, or a method other than GET."
  defexception status: nil, code: nil, message: nil, request_id: nil, param: nil
end

defmodule SchoolDistrictRfp.NotFoundError do
  @moduledoc "404: no record with that id."
  defexception status: nil, code: nil, message: nil, request_id: nil, param: nil
end

defmodule SchoolDistrictRfp.RateLimitError do
  @moduledoc """
  429: `rate_limited` (per minute), `daily_quota_exceeded` or `too_many_failed_attempts`.
  `:retry_after` holds the Retry-After header in seconds, or nil.
  """
  defexception status: 429, code: nil, message: nil, request_id: nil, param: nil, retry_after: nil
end

defmodule SchoolDistrictRfp.ServerError do
  @moduledoc "5xx: `internal_error` or `unavailable`."
  defexception status: nil, code: nil, message: nil, request_id: nil, param: nil
end

defmodule SchoolDistrictRfp.KeyFormatError do
  @moduledoc "The key is missing or does not match `sdr_` plus 20 to 80 letters, digits or underscores."
  defexception status: nil, code: "key_format", message: nil, request_id: nil, param: nil
end
