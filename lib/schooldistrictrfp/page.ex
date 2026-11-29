defmodule SchoolDistrictRfp.Rate do
  @moduledoc "Rate and quota headers of one response. Missing headers are nil."
  defstruct [:limit, :remaining, :reset, :quota_remaining, :request_id]

  @type t :: %__MODULE__{
          limit: integer() | nil,
          remaining: integer() | nil,
          reset: integer() | nil,
          quota_remaining: integer() | nil,
          request_id: String.t() | nil
        }

  @doc false
  def from_headers(headers) do
    %__MODULE__{
      limit: int(headers, "x-ratelimit-limit"),
      remaining: int(headers, "x-ratelimit-remaining"),
      reset: int(headers, "x-ratelimit-reset"),
      quota_remaining: int(headers, "x-quota-requests-remaining"),
      request_id: header(headers, "x-request-id")
    }
  end

  @doc false
  def header(headers, name) do
    case Map.get(headers, name) do
      [v | _] -> v
      v when is_binary(v) -> v
      _ -> nil
    end
  end

  defp int(headers, name) do
    with v when is_binary(v) <- header(headers, name),
         {n, _} <- Integer.parse(String.trim(v)) do
      n
    else
      _ -> nil
    end
  end
end

defmodule SchoolDistrictRfp.Page do
  @moduledoc """
  One page of a list endpoint. `data` is a list of maps with string keys, exactly as the
  API sends them; `meta` holds page, per_page, total, pages and sort; `links` holds
  self, next and prev.
  """
  defstruct data: [], meta: %{}, links: %{}, rate: %SchoolDistrictRfp.Rate{}

  @type t :: %__MODULE__{
          data: [map()],
          meta: map(),
          links: map(),
          rate: SchoolDistrictRfp.Rate.t()
        }

  @doc "True when `links.next` is set."
  @spec next?(t()) :: boolean()
  def next?(%__MODULE__{links: links}), do: is_binary(links["next"])
end
