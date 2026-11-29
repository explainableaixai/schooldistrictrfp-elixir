defmodule SchoolDistrictRfp do
  @moduledoc """
  Elixir client for the SchoolDistrictRFP.com REST API (version 1).

      client = SchoolDistrictRfp.new()   # reads SCHOOLDISTRICTRFP_API_KEY
      {:ok, page} = SchoolDistrictRfp.renewals(client, within_days: 120, category: "erate")
      Enum.each(page.data, &IO.puts(&1["district"] <> "  " <> &1["end_date"]))

  Every endpoint function returns `{:ok, result}` or `{:error, exception}`; the `!`
  variants return the result or raise. List endpoints give a `SchoolDistrictRfp.Page`,
  single records a map with string keys. Parameters are a keyword list or a map:
  nil values are dropped, booleans become `true`/`false`, lists are joined with commas.
  """

  alias SchoolDistrictRfp.{Client, Page}

  @type params :: keyword() | map() | nil
  @type page_result :: {:ok, Page.t()} | {:error, Exception.t()}
  @type record_result :: {:ok, map()} | {:error, Exception.t()}

  @doc """
  Builds a client.

  Options:

    * `:api_key` - defaults to `System.get_env("SCHOOLDISTRICTRFP_API_KEY")`, then
      `Application.get_env(:schooldistrictrfp, :api_key)`.
    * `:base_url` - default `"https://www.schooldistrictrfp.com/api/v1"`.
    * `:timeout` - receive timeout in ms, default 30000.
    * `:user_agent` - User-Agent header.
    * `:max_retries` - retries on 429 `rate_limited` and 503, default 2.
    * `:req_options` - extra options merged into every `Req.request/1` call (for
      example `connect_options:` for a proxy, or `adapter:` in tests).

  Raises `SchoolDistrictRfp.KeyFormatError` when the key is missing or malformed.
  """
  @spec new(keyword()) :: Client.t()
  defdelegate new(opts \\ []), to: Client

  @doc "GET / : service name, version, endpoints and counts."
  @spec index(Client.t()) :: record_result
  def index(c), do: Client.get_record(c, "/")

  @doc "GET /districts."
  @spec districts(Client.t(), params) :: page_result
  def districts(c, params \\ []), do: Client.get_page(c, "/districts", params)

  @doc "GET /districts/{leaid} (7-digit NCES ID) with top suppliers, categories and renewals."
  @spec district(Client.t(), String.t()) :: record_result
  def district(c, leaid), do: Client.get_record(c, "/districts/" <> Client.segment(leaid))

  @doc "GET /districts/{leaid}/contracts."
  @spec district_contracts(Client.t(), String.t(), params) :: page_result
  def district_contracts(c, leaid, params \\ []),
    do: Client.get_page(c, "/districts/" <> Client.segment(leaid) <> "/contracts", params)

  @doc "GET /contracts."
  @spec contracts(Client.t(), params) :: page_result
  def contracts(c, params \\ []), do: Client.get_page(c, "/contracts", params)

  @doc "GET /contracts/{id}, ids like `C001819`."
  @spec contract(Client.t(), String.t()) :: record_result
  def contract(c, id), do: Client.get_record(c, "/contracts/" <> Client.segment(id))

  @doc "GET /renewals: contracts ending within `within_days` (default 180)."
  @spec renewals(Client.t(), params) :: page_result
  def renewals(c, params \\ []), do: Client.get_page(c, "/renewals", params)

  @doc "GET /certificates (Texas Form 1295)."
  @spec certificates(Client.t(), params) :: page_result
  def certificates(c, params \\ []), do: Client.get_page(c, "/certificates", params)

  @doc "GET /certificates/{id}, ids like `2026-1457357`."
  @spec certificate(Client.t(), String.t()) :: record_result
  def certificate(c, id), do: Client.get_record(c, "/certificates/" <> Client.segment(id))

  @doc "GET /suppliers."
  @spec suppliers(Client.t(), params) :: page_result
  def suppliers(c, params \\ []), do: Client.get_page(c, "/suppliers", params)

  @doc "GET /suppliers/{id}."
  @spec supplier(Client.t(), String.t()) :: record_result
  def supplier(c, id), do: Client.get_record(c, "/suppliers/" <> Client.segment(id))

  @doc "GET /suppliers/{id}/contracts."
  @spec supplier_contracts(Client.t(), String.t(), params) :: page_result
  def supplier_contracts(c, id, params \\ []),
    do: Client.get_page(c, "/suppliers/" <> Client.segment(id) <> "/contracts", params)

  @doc "GET /categories: the 23 categories as a list of maps."
  @spec categories(Client.t()) :: {:ok, [map()]} | {:error, Exception.t()}
  def categories(c) do
    with {:ok, page} <- Client.get_page(c, "/categories", nil), do: {:ok, page.data}
  end

  @doc "GET /meetings (needs at least one filter)."
  @spec meetings(Client.t(), params) :: page_result
  def meetings(c, params \\ []), do: Client.get_page(c, "/meetings", params)

  @doc "GET /meetings/{id} with agenda items in order and contracts."
  @spec meeting(Client.t(), String.t()) :: record_result
  def meeting(c, id), do: Client.get_record(c, "/meetings/" <> Client.segment(id))

  @doc "GET /agenda-items (needs at least one filter; `q` matches when all words appear)."
  @spec agenda_items(Client.t(), params) :: page_result
  def agenda_items(c, params \\ []), do: Client.get_page(c, "/agenda-items", params)

  @doc "GET /usage, optional `days` from 1 to 90."
  @spec usage(Client.t(), pos_integer() | nil) :: record_result
  def usage(c, days \\ nil), do: Client.get_record(c, "/usage", days: days)

  @doc "One page of any list path, for example `\"/contracts\"`."
  @spec page(Client.t(), String.t(), params) :: page_result
  def page(c, path, params \\ []), do: Client.get_page(c, path, params)

  # {name, arity, default for the last argument or :none}
  for {name, arity, default} <- [
        {:index, 1, :none},
        {:districts, 2, []},
        {:district, 2, :none},
        {:district_contracts, 3, []},
        {:contracts, 2, []},
        {:contract, 2, :none},
        {:renewals, 2, []},
        {:certificates, 2, []},
        {:certificate, 2, :none},
        {:suppliers, 2, []},
        {:supplier, 2, :none},
        {:supplier_contracts, 3, []},
        {:categories, 1, :none},
        {:meetings, 2, []},
        {:meeting, 2, :none},
        {:agenda_items, 2, []},
        {:usage, 2, nil},
        {:page, 3, []}
      ] do
    args = Macro.generate_arguments(arity, __MODULE__)

    head_args =
      if default == :none,
        do: args,
        else:
          List.update_at(args, -1, fn last -> quote(do: unquote(last) \\ unquote(default)) end)

    bang = :"#{name}!"

    @doc "Same as `#{name}/#{arity}` but returns the result or raises."
    def unquote(bang)(unquote_splicing(head_args)) do
      case unquote(name)(unquote_splicing(args)) do
        {:ok, result} -> result
        {:error, error} -> raise error
      end
    end
  end

  @doc """
  Lazily streams every record of a list path, requesting page 1, 2, ... with
  `per_page: 100` until `links.next` is null. Raises on the first error.

      client
      |> SchoolDistrictRfp.iterate("/renewals", within_days: 90, state: "TX")
      |> Stream.filter(& &1["has_renewal_options"])
      |> Enum.take(50)
  """
  @spec iterate(Client.t(), String.t(), params) :: Enumerable.t()
  def iterate(c, path, params \\ []) do
    base = to_keyword(params)

    Stream.resource(
      fn -> 1 end,
      fn
        :done ->
          {:halt, :done}

        n ->
          query = base |> Keyword.drop([:page, :per_page]) |> Kernel.++(page: n, per_page: 100)

          case Client.get_page(c, path, query) do
            {:ok, page} -> {page.data, if(Page.next?(page), do: n + 1, else: :done)}
            {:error, error} -> raise error
          end
      end,
      fn _ -> :ok end
    )
  end

  @doc "CSV text for one page of a list path (sets `format=csv`)."
  @spec csv(Client.t(), String.t(), params) :: {:ok, String.t()} | {:error, Exception.t()}
  def csv(c, path, params \\ []) do
    with {:ok, text, _resp} <- Client.get_text(c, path, put_format(params)), do: {:ok, text}
  end

  @doc """
  Writes every page of a list path to `file` as one CSV, header once, following the
  `Link: rel="next"` header. Writes to `file <> ".part"` first and renames when done.
  `per_page` defaults to 1000. Returns `{:ok, data_rows}`.
  """
  @spec download_csv(Client.t(), String.t(), params, Path.t()) ::
          {:ok, non_neg_integer()} | {:error, Exception.t()}
  def download_csv(c, path, params, file) do
    query = params |> put_format() |> Keyword.put_new(:per_page, 1000)
    part = file <> ".part"
    File.mkdir_p!(Path.dirname(file))

    result =
      File.open(part, [:write, :utf8], fn io ->
        csv_pages(c, Client.get_text(c, path, query), io, true, 0)
      end)

    case result do
      {:ok, {:ok, rows}} ->
        File.rename!(part, file)
        {:ok, rows}

      {:ok, {:error, _} = error} ->
        error

      {:error, reason} ->
        {:error,
         %SchoolDistrictRfp.Error{
           code: "io_error",
           message: "could not write #{file}: #{inspect(reason)}"
         }}
    end
  end

  defp csv_pages(_c, {:error, _} = error, _io, _first, _rows), do: error

  defp csv_pages(c, {:ok, text, resp}, io, first, rows) do
    {header, rest} = split_header(text)
    if first, do: IO.write(io, ensure_newline(header))
    rows = if rest == "", do: rows, else: rows + count_records(rest)
    if rest != "", do: IO.write(io, ensure_newline(rest))

    case next_link(SchoolDistrictRfp.Rate.header(resp.headers, "link")) do
      nil -> {:ok, rows}
      next -> csv_pages(c, Client.get_text_url(c, next), io, false, rows)
    end
  end

  @doc false
  def next_link(nil), do: nil

  def next_link(header) do
    case Regex.run(~r/<([^>]+)>\s*;\s*rel="?next"?/, header) do
      [_, url] -> url
      _ -> nil
    end
  end

  @doc false
  def split_header(text), do: split_header(text, 0, false)

  defp split_header(text, i, _quoted) when i >= byte_size(text), do: {text, ""}

  defp split_header(text, i, quoted) do
    case :binary.at(text, i) do
      ?" ->
        split_header(text, i + 1, not quoted)

      ?\n when not quoted ->
        {binary_part(text, 0, i + 1), binary_part(text, i + 1, byte_size(text) - i - 1)}

      _ ->
        split_header(text, i + 1, quoted)
    end
  end

  @doc false
  def count_records(text) do
    {n, content, _q} =
      for <<ch <- text>>, reduce: {0, false, false} do
        {n, content, quoted} ->
          cond do
            ch == ?" -> {n, true, not quoted}
            ch == ?\n and not quoted -> {if(content, do: n + 1, else: n), false, quoted}
            ch == ?\r -> {n, content, quoted}
            true -> {n, true, quoted}
          end
      end

    if content, do: n + 1, else: n
  end

  defp ensure_newline(s), do: if(String.ends_with?(s, "\n"), do: s, else: s <> "\n")

  defp put_format(params), do: params |> to_keyword() |> Keyword.put(:format, "csv")

  defp to_keyword(nil), do: []
  defp to_keyword(params) when is_list(params), do: params

  defp to_keyword(params) when is_map(params),
    do:
      Enum.map(params, fn {k, v} ->
        {if(is_atom(k), do: k, else: String.to_atom(to_string(k))), v}
      end)
end
