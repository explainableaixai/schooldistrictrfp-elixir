# SchoolDistrictRfp

An Elixir client for the SchoolDistrictRFP.com API, built on Req and Jason. It is meant for BEAM applications that track K-12 buying activity: a GenServer that keeps the next quarter of contract end dates in memory, an Oban worker that writes a weekly export, or a LiveView page that shows a district's history before a sales visit.

```elixir
client = SchoolDistrictRfp.new()
{:ok, page} = SchoolDistrictRfp.renewals(client, within_days: 120, category: "cybersecurity")
```

Functions return tagged tuples, every one has a bang twin, and long result sets come back as lazy streams.

## Contents of the dataset

The API serves five linked collections. All counts below are rounded down and grow with each weekly refresh.

- **Contract items** approved by Texas school boards: 42,000+ rows with supplier, amount, start and end dates, term, renewal options, cooperative contract and a link to the source agenda.
- **Form 1295 certificates** filed for Texas school district contracts since January 2021: 136,000+ records. The certificate is the disclosure of interested parties that the [Texas Ethics Commission](https://www.ethics.state.tx.us/filinginfo/1295/) requires before a district signs certain contracts.
- **Suppliers** found across those two sets: 35,000+, each with district counts and top categories.
- **Districts**: 19,700+ US school districts keyed by NCES LEA ID, with enrollment and FY2023 spending taken from the federal [school district finance survey (F-33)](https://nces.ed.gov/ccd/f33agency.asp).
- **Board meetings** in 43 states: 36,000+ meetings holding 860,000+ agenda items.

Contract items and certificates are tagged with 23 categories that group into families such as Facilities, Goods, Services and Technology.

## The problem this package solves

Most K-12 contracts run for a fixed term, often one year with a set number of optional renewals. When the last option is used up, the district has to buy again, which usually means a new solicitation. A supplier who knows that date months ahead can prepare; one who learns about it from the posted RFP is already late.

Those dates are written in board agendas, scattered over hundreds of districts and many formats. The API puts them in one field, `end_date`, with `days_to_end` and `renewal_options` next to it. The Elixir client then lets you treat that list as data inside your own supervision tree, where it can drive alerts, CRM updates and territory reports.

## Installing

Add the dependency to `mix.exs`:

```elixir
def deps do
  [
    {:schooldistrictrfp, "~> 1.0"}
  ]
end
```

Then run `mix deps.get`. The package needs Elixir 1.13 or later and pulls in `req` and `jason`, nothing else.

Access requires an API key, which comes with a paid data licence requested through the quote form on the site. A key has the shape `sdr_live_` plus 32 letters and digits.

## Configuration

`SchoolDistrictRfp.new/1` looks for the key in three places, in order: the `:api_key` option, the `SCHOOLDISTRICTRFP_API_KEY` environment variable, then application config. In a release, the usual place is `config/runtime.exs`:

```elixir
# config/runtime.exs
config :schooldistrictrfp, api_key: System.fetch_env!("SCHOOLDISTRICTRFP_API_KEY")
```

The other options are:

| Option | Default | Meaning |
|---|---|---|
| `:base_url` | `"https://www.schooldistrictrfp.com/api/v1"` | API root without a trailing slash |
| `:timeout` | `30_000` | Req `receive_timeout` in milliseconds |
| `:user_agent` | `"schooldistrictrfp-elixir/1.0.0 (+https://www.schooldistrictrfp.com/api/)"` | sent on every call |
| `:max_retries` | `2` | how often to retry 429 `rate_limited` and 503 |
| `:req_options` | `[]` | merged into each `Req.request/1`, for `connect_options`, `adapter` or `plug` |

The key is checked against `^sdr_[A-Za-z0-9_]{20,80}$` when the struct is built. A bad or missing key raises `SchoolDistrictRfp.KeyFormatError` straight away, so a misconfigured release fails at boot instead of on the first scheduled run. The `Inspect` protocol for the client struct prints `api_key: sdr_***`, which keeps the secret out of crash reports, `:sys.get_state/1` output and Logger metadata.

## A short IEx session

```elixir
iex> c = SchoolDistrictRfp.new()
#SchoolDistrictRfp.Client<base_url: https://www.schooldistrictrfp.com/api/v1, api_key: sdr_***>

iex> SchoolDistrictRfp.categories!(c) |> Enum.map(& &1["id"]) |> Enum.take(5)
["construction", "custodial", "energy-utilities", "maintenance-repair", "athletics-fine-arts"]

iex> d = SchoolDistrictRfp.district!(c, "4825170")
iex> {d["name"], d["enrollment"], d["contracts"]}
{"KATY ISD", 92667, 223}

iex> page = SchoolDistrictRfp.renewals!(c, district: "4823640", within_days: 365)
iex> hd(page.data) |> Map.take(["id", "end_date", "renewal_options"])
%{"end_date" => "2026-11-30", "id" => "C000519", "renewal_options" => "two optional one-year renewals"}
```

Records are maps with string keys, exactly as the JSON arrives. Pattern matching on `%{"end_date" => date}` works without any conversion step, and new fields added by the API appear without a library upgrade.

## Function reference

| Function | HTTP call | Success value |
|---|---|---|
| `index(c)` | `GET /` | map with name, version, endpoints and counts |
| `districts(c, params)` | `GET /districts` | `%Page{}` |
| `district(c, leaid)` | `GET /districts/{leaid}` | profile map with top suppliers, top categories, upcoming renewals, recent contracts, recent meetings |
| `district_contracts(c, leaid, params)` | `GET /districts/{leaid}/contracts` | `%Page{}` |
| `contracts(c, params)` | `GET /contracts` | `%Page{}` |
| `contract(c, id)` | `GET /contracts/{id}` | map |
| `renewals(c, params)` | `GET /renewals` | `%Page{}`, end date ascending |
| `certificates(c, params)` | `GET /certificates` | `%Page{}` |
| `certificate(c, id)` | `GET /certificates/{id}` | map |
| `suppliers(c, params)` | `GET /suppliers` | `%Page{}` |
| `supplier(c, id)` | `GET /suppliers/{id}` | map with districts served and upcoming end dates |
| `supplier_contracts(c, id, params)` | `GET /suppliers/{id}/contracts` | `%Page{}` |
| `categories(c)` | `GET /categories` | list of 23 maps |
| `meetings(c, params)` | `GET /meetings` | `%Page{}` |
| `meeting(c, id)` | `GET /meetings/{id}` | map with ordered `items` and `contracts` |
| `agenda_items(c, params)` | `GET /agenda-items` | `%Page{}` |
| `usage(c, days \\ nil)` | `GET /usage` | map with key, limits, today, history, by_endpoint |
| `page(c, path, params)` | any list path | `%Page{}` |
| `iterate(c, path, params)` | any list path, all pages | `Stream` of maps |
| `csv(c, path, params)` | any list path with `format=csv` | CSV text |
| `download_csv(c, path, params, file)` | all CSV pages | number of data rows |

Each endpoint function returns `{:ok, value}` or `{:error, exception}`. The bang version, for example `renewals!/2`, returns the value or raises the exception. Use the tuple form inside `with` chains and workers that must keep running; use the bang form in scripts and IEx.

## Filtering

Parameters are a keyword list or a map. The client encodes them before the request:

- `nil` values are skipped, so you can pass optional filters straight from a form or a job's args.
- `true` and `false` become the strings the API expects.
- Lists become comma separated values. Inside one filter, a comma means OR: `category: ["erate", "networks-telecom"]` matches either.
- `%Date{}` is printed in ISO 8601, `YYYY-MM-DD`.

The contract endpoints take `state`, `district` (up to 50 LEA IDs), `district_name`, `category`, `supplier` (up to 20 IDs), `supplier_name`, `q`, `min_value`, `max_value`, `has_amount`, `multi_award`, `has_renewal_options`, `cooperative`, `meeting_from`, `meeting_to`, `end_from`, `end_to` and `ending_within_days`. The renewals endpoint replaces the last three with `within_days`, from 1 to 1825 with a default of 180.

Sort keys go in `sort`; prefix a minus for descending order, as in `sort: "-amount"`. Parameters the API does not recognise are rejected with `unknown_parameter`, which protects you from a silent typo in a cron job. Meetings and agenda items need at least one filter, for example `state: "OH"` or a `district` LEA ID.

## Streams, pages and CSV

`%SchoolDistrictRfp.Page{}` has four fields: `data`, `meta` (page, per_page, total, pages, sort), `links` (self, next, prev) and `rate`. `Page.next?/1` tells you whether there is more.

`iterate/3` wraps the paging in `Stream.resource/3`. It requests 100 rows per call and moves to the next page only when the consumer asks for more, so `Enum.take(stream, 20)` makes a single request. Because a stream cannot return an error tuple halfway through, `iterate/3` raises the error struct; wrap the pipeline in `try` if your process should survive it.

```elixir
c
|> SchoolDistrictRfp.iterate("/contracts", state: "TX", category: "food-nutrition", has_amount: true)
|> Stream.filter(&(&1["amount_usd"] >= 1_000_000))
|> Enum.group_by(& &1["district"])
```

For exports, `download_csv/4` asks for CSV pages of up to 1000 rows, follows the `Link: rel="next"` header, writes the header row once, and returns `{:ok, rows}`. It writes to `file <> ".part"` and renames at the end, so a reader on the same disk never picks up a half file. Nested lists such as categories are joined with `|`. If you only need one page as a string, `csv/3` returns it.

## Error modules

Every module below has the fields `status`, `code`, `message`, `request_id` and `param`. `SchoolDistrictRfp.Error.error?/1` returns true for all of them.

| Module | HTTP status | Codes you may see |
|---|---|---|
| `SchoolDistrictRfp.AuthenticationError` | 401, 403 | `missing_api_key`, `invalid_api_key`, `key_revoked`, `key_expired` |
| `SchoolDistrictRfp.InvalidRequestError` | 400, 405 | `invalid_parameter`, `unknown_parameter`, `missing_parameter`, `method_not_allowed` |
| `SchoolDistrictRfp.NotFoundError` | 404 | `not_found` |
| `SchoolDistrictRfp.RateLimitError` | 429 | `rate_limited`, `daily_quota_exceeded`, `too_many_failed_attempts`, plus `retry_after` |
| `SchoolDistrictRfp.ServerError` | 500, 503 | `internal_error`, `unavailable` |
| `SchoolDistrictRfp.KeyFormatError` | none | raised by `new/1` |
| `SchoolDistrictRfp.Error` | none or other | `network_error`, `invalid_response`, `io_error` |

A match in a `case` keeps the handling explicit:

```elixir
case SchoolDistrictRfp.contracts(c, end_from: "next spring") do
  {:ok, page} -> page.data
  {:error, %SchoolDistrictRfp.InvalidRequestError{param: p, message: m}} -> Logger.warning("#{p}: #{m}")
  {:error, %SchoolDistrictRfp.AuthenticationError{}} -> raise "rotate the API key"
  {:error, other} -> {:error, other}
end
```

Include `request_id` when you report a problem to info@alpha-quantum.com; it identifies the exact call on our side.

## Rate limits, Retry-After and quota

Each key has a per-minute limit and a daily quota. Every page carries `%SchoolDistrictRfp.Rate{}` built from the response headers:

| Header | Field |
|---|---|
| `X-RateLimit-Limit` | `limit` |
| `X-RateLimit-Remaining` | `remaining` |
| `X-RateLimit-Reset` | `reset` (unix seconds) |
| `X-Quota-Requests-Remaining` | `quota_remaining` |
| `X-Request-Id` | `request_id` |

On 429 with code `rate_limited`, and on 503, the client sleeps for the `Retry-After` value (at most 60 seconds, 2 when absent) and tries again, up to `:max_retries` times. Req's own retry step is switched off so the two mechanisms do not stack. A `daily_quota_exceeded` answer is returned at once, since no short wait will clear it.

The sleep happens in the calling process. Inside a GenServer that means the server is busy for those seconds, so put API calls in a `Task` or a job worker when other callers depend on a fast reply. `usage/2` returns the key's limits and today's counts if you want to check headroom before a large export.

## Recipes

### A GenServer that caches upcoming renewals

`examples/renewals_worker.ex` is a complete module. The core idea fits in a few lines: refresh on start, schedule the next refresh with `Process.send_after/3`, and answer reads from state.

```elixir
def init(opts) do
  {:ok, %{client: SchoolDistrictRfp.new(), category: opts[:category], rows: []}, {:continue, :refresh}}
end

def handle_continue(:refresh, state), do: {:noreply, refresh(state)}
def handle_info(:refresh, state), do: {:noreply, refresh(state)}

defp refresh(state) do
  Process.send_after(self(), :refresh, :timer.hours(24))
  rows = SchoolDistrictRfp.iterate(state.client, "/renewals", within_days: 120, category: state.category)
  %{state | rows: Enum.to_list(rows)}
end
```

Add `{MyApp.RenewalsWorker, category: "transportation"}` to your application's children. Your Phoenix controllers and LiveViews can then call `MyApp.RenewalsWorker.upcoming/0` without touching the network.

### An Oban cron worker for the weekly export

Oban gives you retries, uniqueness and a record of each run. The worker below writes one CSV per category every Monday.

```elixir
defmodule MyApp.Workers.RenewalExport do
  use Oban.Worker, queue: :exports, max_attempts: 3

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"category" => category}}) do
    client = SchoolDistrictRfp.new()
    file = "/data/exports/renewals-#{category}.csv"

    case SchoolDistrictRfp.download_csv(client, "/renewals", [within_days: 270, category: category], file) do
      {:ok, _rows} -> :ok
      {:error, %SchoolDistrictRfp.RateLimitError{code: "daily_quota_exceeded"}} -> {:snooze, 3600}
      {:error, error} -> {:error, error}
    end
  end
end

# config/config.exs
config :my_app, Oban,
  queues: [exports: 1],
  plugins: [
    {Oban.Plugins.Cron,
     crontab: [{"0 6 * * 1", MyApp.Workers.RenewalExport, args: %{category: "transportation"}}]}
  ]
```

Returning `{:snooze, 3600}` on an exhausted quota asks Oban to try again in an hour instead of burning an attempt.

### A Quantum job for agenda alerts

If you already run Quantum, a scheduled function is enough. This one looks for board items mentioning a phrase in the last week and posts each match to your team chat.

```elixir
# config/config.exs
config :my_app, MyApp.Scheduler,
  jobs: [{"30 7 * * *", {MyApp.AgendaAlerts, :run, ["school safety", "OH"]}}]

defmodule MyApp.AgendaAlerts do
  def run(words, state) do
    SchoolDistrictRfp.new()
    |> SchoolDistrictRfp.iterate("/agenda-items", state: state, q: words, from: Date.add(Date.utc_today(), -7))
    |> Enum.each(&MyApp.Chat.post("#{&1["district"]} #{&1["date"]}: #{&1["title"]}"))
  end
end
```

The `q` filter on agenda items matches only when every word appears, which keeps alert noise low.

### Comparing a supplier across districts

To see where a competitor holds contracts, start from the supplier record and then list its contract items by end date. Supplier IDs are slugs; the one below is masked.

```elixir
id = "[supplier-id]"   # the id of █████ Inc.
s = SchoolDistrictRfp.supplier!(c, id)
IO.puts("#{s["name"]} works with #{s["districts"]} districts")

c
|> SchoolDistrictRfp.iterate("/suppliers/#{id}/contracts", has_renewal_options: true, sort: "end_date")
|> Enum.each(&IO.puts("#{&1["district"]}  #{&1["end_date"]}  #{&1["amount_text"]}"))
```

### Briefings for many districts at once

Before a territory review, a manager may want one line per account. `Task.async_stream/3` fans the detail calls out while keeping concurrency bounded, which matters because every call counts against the same per-minute limit.

```elixir
leaids = ["4823640", "4816230", "4825170"]   # Houston ISD, Dallas ISD, Katy ISD

leaids
|> Task.async_stream(&SchoolDistrictRfp.district(c, &1), max_concurrency: 3, timeout: 60_000)
|> Enum.map(fn {:ok, {:ok, d}} -> {d["name"], d["enrollment"], length(d["upcoming_renewals"] || [])} end)
```

Each tuple gives the district name, its enrollment and how many contracts on file end soon. Because the LEA ID is the federal identifier, you can join these rows with your own NCES extracts in Explorer or Ecto without matching on names, which differ in spelling between sources.

## Testing code that uses the client

You do not need network access to test your own modules. Pass an adapter through `:req_options` and answer requests in-process, which is exactly how this package's suite runs:

```elixir
adapter = fn request ->
  body = Jason.encode!(%{"data" => [], "meta" => %{"total" => 0}, "links" => %{"next" => nil}})
  {request, Req.Response.new(status: 200, body: body)}
end

c = SchoolDistrictRfp.new(api_key: "sdr_live_" <> String.duplicate("a", 32), req_options: [adapter: adapter])
```

Req versions that prefer `Req.Test` stubs work too: pass `plug: {Req.Test, MyStub}` in `:req_options`.

## FAQ

### Why tuples and bang functions instead of one style?

Workers and `with` pipelines need errors as values so they can choose to snooze, skip or crash. Scripts and IEx sessions are clearer with exceptions. The bang functions are generated from the tuple versions, so their behaviour cannot drift apart.

### Can I run many requests concurrently?

Yes, the client struct is plain data and can be shared between processes. Keep the per-minute limit in mind: `Task.async_stream/3` with `max_concurrency: 4` is a reasonable ceiling for most keys, and the retry logic will absorb an occasional 429.

### How do I route traffic through an HTTP proxy?

Set Mint's proxy option through Req: `req_options: [connect_options: [proxy: {:http, "proxy.internal", 3128, []}]]`. The client passes these options through unchanged.

### Are amounts floats or decimals?

`amount_usd` arrives as a JSON number and Jason decodes it to a float. For accounting work, convert with `Decimal.from_float/1` in your own code. The original wording of the amount is kept in `amount_text`.

### What is the difference between a contract item and a certificate?

A contract item is a board approval recorded in a meeting agenda, with terms and dates. A Form 1295 certificate is the disclosure a business files with the state for a contract; it gives supplier, contract number and acknowledgement date but no end date.

### How fresh is the data?

The service is refreshed every week. A daily job is enough for most alerting, and a weekly export matches the refresh cycle. Compare `meta["total"]` between runs if you want to log how many rows were added.

### Does the package start any processes?

No. There is no application callback and no pool beyond what Req and Finch manage. Nothing runs until you call a function.

## Links

- API reference and field list: [SchoolDistrictRFP.com API documentation](https://www.schooldistrictrfp.com/api/)
- Hex package: [hex.pm/packages/schooldistrictrfp](https://hex.pm/packages/schooldistrictrfp)
- Docs on HexDocs: [hexdocs.pm/schooldistrictrfp](https://hexdocs.pm/schooldistrictrfp)
- Source and issue tracker: [github.com/explainableaixai/schooldistrictrfp-elixir](https://github.com/explainableaixai/schooldistrictrfp-elixir)
- HTTP status and header semantics: [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110)
- Email: info@alpha-quantum.com

## License

Released under the MIT license. Copyright (c) 2026 Alpha Quantum.
