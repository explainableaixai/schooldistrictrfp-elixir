# Changelog

## 1.0.0

First release of the `schooldistrictrfp` Hex package.

- `SchoolDistrictRfp.new/1`: API key from the option, `SCHOOLDISTRICTRFP_API_KEY` or application config, checked before any request; base URL, timeout (30 s), User-Agent, max retries (2) and pass-through `:req_options`. `inspect/1` hides the key.
- One function per endpoint, each with a `!` variant: `districts`, `district`, `district_contracts`, `contracts`, `contract`, `renewals`, `certificates`, `certificate`, `suppliers`, `supplier`, `supplier_contracts`, `categories`, `meetings`, `meeting`, `agenda_items`, `usage`, `index`.
- `SchoolDistrictRfp.Page` with data, meta, links and `SchoolDistrictRfp.Rate` from the rate and quota headers.
- `iterate/3` (lazy `Stream` over every page), `csv/3` and `download_csv/4` (all pages, header once).
- Query encoding: nils dropped, booleans as `true`/`false`, lists joined with commas, `Date` as ISO 8601.
- Retries on 429 `rate_limited` and 503 using Retry-After (capped at 60 seconds).
- Exceptions: `SchoolDistrictRfp.Error`, `AuthenticationError`, `InvalidRequestError`, `NotFoundError`, `RateLimitError`, `ServerError`, `KeyFormatError`.
- Examples: a GenServer that refreshes renewals daily, a weekly CSV export, agenda search and a district briefing.
