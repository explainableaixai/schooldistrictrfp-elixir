defmodule SchoolDistrictRfpTest do
  use ExUnit.Case, async: false

  alias SchoolDistrictRfp.{
    AuthenticationError,
    Client,
    Error,
    InvalidRequestError,
    KeyFormatError,
    NotFoundError,
    Page,
    RateLimitError,
    ServerError
  }

  # Offline: Req's :adapter option answers every request in-process from the masked
  # fixtures. Nothing leaves the machine.

  @key "sdr_live_AbCdEfGhIjKlMnOpQrStUvWxYz123456"
  @fixtures "fixtures/api_fixtures.json"
            |> Path.expand(__DIR__)
            |> File.read!()
            |> Jason.decode!()
  @prod "https://www.schooldistrictrfp.com/api/v1"
  @base "http://sdr.test/api/v1"

  defmodule FakeAdapter do
    @moduledoc false
    # Answers each request with the next scripted reply and records the request.
    def install(replies) do
      :persistent_term.put(__MODULE__, replies)
      :persistent_term.put({__MODULE__, :seen}, [])
    end

    def seen, do: :persistent_term.get({__MODULE__, :seen}) |> Enum.reverse()

    def run(request) do
      :persistent_term.put({__MODULE__, :seen}, [
        request | :persistent_term.get({__MODULE__, :seen})
      ])

      case :persistent_term.get(__MODULE__) do
        [reply | rest] ->
          :persistent_term.put(__MODULE__, rest)

          case reply do
            %{__exception__: true} = e -> {request, e}
            resp -> {request, resp}
          end

        [] ->
          {request, Req.Response.new(status: 500, body: "{}")}
      end
    end
  end

  defp local(text), do: String.replace(text, @prod, @base)

  defp json(status, body, headers \\ %{}) do
    Req.Response.new(
      status: status,
      body: body |> Jason.encode!() |> local(),
      headers: Map.merge(%{"content-type" => ["application/json; charset=utf-8"]}, headers)
    )
  end

  defp fixture(name, headers \\ %{}) do
    f = @fixtures[name]
    json(f["status"], f["body"], headers)
  end

  defp error_body(status, code, message) do
    template = @fixtures["error_404"]["body"]["error"]
    %{"error" => Map.merge(template, %{"status" => status, "code" => code, "message" => message})}
  end

  defp client(replies, opts \\ []) do
    FakeAdapter.install(replies)

    SchoolDistrictRfp.new(
      Keyword.merge([api_key: @key, base_url: @base, req_options: [adapter: FakeAdapter]], opts)
    )
  end

  defp header(req, name), do: req |> Req.Request.get_header(name) |> List.first()

  defp tmp_dir do
    dir = Path.join(System.tmp_dir!(), "sdr-elixir-test-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    dir
  end

  describe "API key" do
    test "malformed key raises before any request and is not echoed" do
      FakeAdapter.install([])

      error =
        assert_raise KeyFormatError, fn ->
          SchoolDistrictRfp.new(api_key: "sk_wrong_secret_value")
        end

      refute error.message =~ "sk_wrong_secret_value"
      assert_raise KeyFormatError, fn -> SchoolDistrictRfp.new(api_key: "sdr_short") end
      assert FakeAdapter.seen() == []
    end

    test "missing key names the environment variable" do
      previous = System.get_env("SCHOOLDISTRICTRFP_API_KEY")
      System.delete_env("SCHOOLDISTRICTRFP_API_KEY")

      try do
        error = assert_raise KeyFormatError, fn -> SchoolDistrictRfp.new() end
        assert error.message =~ "SCHOOLDISTRICTRFP_API_KEY"
      after
        if previous, do: System.put_env("SCHOOLDISTRICTRFP_API_KEY", previous)
      end
    end

    test "key from the environment, hidden from inspect" do
      previous = System.get_env("SCHOOLDISTRICTRFP_API_KEY")
      System.put_env("SCHOOLDISTRICTRFP_API_KEY", @key)

      try do
        c = SchoolDistrictRfp.new(base_url: @base, req_options: [adapter: FakeAdapter])
        FakeAdapter.install([fixture("categories")])
        assert {:ok, cats} = SchoolDistrictRfp.categories(c)
        assert length(cats) == 23
        refute inspect(c) =~ @key
      after
        if previous,
          do: System.put_env("SCHOOLDISTRICTRFP_API_KEY", previous),
          else: System.delete_env("SCHOOLDISTRICTRFP_API_KEY")
      end
    end
  end

  describe "requests" do
    test "sends X-API-Key and the User-Agent" do
      c = client([fixture("usage")])
      assert {:ok, usage} = SchoolDistrictRfp.usage(c, 7)
      assert usage["limits"]["requests_per_minute"] == 30
      [req] = FakeAdapter.seen()
      assert req.url.path == "/api/v1/usage"
      assert req.url.query == "days=7"
      assert header(req, "x-api-key") == @key
      assert header(req, "authorization") == nil

      assert header(req, "user-agent") ==
               "schooldistrictrfp-elixir/1.0.0 (+https://www.schooldistrictrfp.com/api/)"
    end

    test "encodes lists, booleans, dates and drops nils" do
      c = client([fixture("contracts_page")])

      SchoolDistrictRfp.contracts!(c,
        category: ["transportation", "erate"],
        has_renewal_options: true,
        cooperative: false,
        supplier_name: nil,
        q: "school bus",
        end_from: ~D[2027-01-01],
        min_value: 50_000
      )

      [req] = FakeAdapter.seen()

      assert req.url.query ==
               "category=transportation,erate&has_renewal_options=true&cooperative=false" <>
                 "&q=school%20bus&end_from=2027-01-01&min_value=50000"
    end

    test "escapes path ids" do
      c = client([json(200, %{"data" => %{"id" => "x"}})])
      SchoolDistrictRfp.supplier!(c, "a/b c")
      [req] = FakeAdapter.seen()
      assert req.url.path == "/api/v1/suppliers/a%2Fb%20c"
    end

    test "every list function hits its path" do
      names = ~w(districts_page contracts_page contracts_page contracts_page certificates_page
                 suppliers_page meetings_page agenda_items_page)

      c = client(Enum.map(names, &fixture/1))
      SchoolDistrictRfp.districts!(c, state: "TX")
      SchoolDistrictRfp.district_contracts!(c, "4825170")
      SchoolDistrictRfp.supplier_contracts!(c, "example-supplier-s")
      SchoolDistrictRfp.contracts!(c, state: "TX")
      SchoolDistrictRfp.certificates!(c, %{district: "4825170"})
      SchoolDistrictRfp.suppliers!(c)
      SchoolDistrictRfp.meetings!(c, district: "4825170")
      SchoolDistrictRfp.agenda_items!(c, district: "4825170")

      assert Enum.map(FakeAdapter.seen(), & &1.url.path) == [
               "/api/v1/districts",
               "/api/v1/districts/4825170/contracts",
               "/api/v1/suppliers/example-supplier-s/contracts",
               "/api/v1/contracts",
               "/api/v1/certificates",
               "/api/v1/suppliers",
               "/api/v1/meetings",
               "/api/v1/agenda-items"
             ]
    end
  end

  describe "responses" do
    test "page with meta, links and rate headers" do
      headers = %{
        "x-ratelimit-limit" => ["30"],
        "x-ratelimit-remaining" => ["29"],
        "x-ratelimit-reset" => ["1795000000"],
        "x-quota-requests-remaining" => ["296"],
        "x-request-id" => ["b0dd64b74e59c39a"]
      }

      c = client([fixture("renewals_page", headers)])
      assert {:ok, %Page{} = page} = SchoolDistrictRfp.renewals(c, within_days: 365)
      assert [%{"id" => "C000519"}, %{"id" => "C000520"}] = page.data
      assert page.meta["total"] == 1774
      assert page.meta["sort"] == "end_date"
      assert Page.next?(page)
      assert page.links["prev"] == nil
      assert page.rate.limit == 30
      assert page.rate.remaining == 29
      assert page.rate.reset == 1_795_000_000
      assert page.rate.quota_remaining == 296
      assert page.rate.request_id == "b0dd64b74e59c39a"
    end

    test "single record returns the data map" do
      c = client([fixture("district")])
      assert {:ok, d} = SchoolDistrictRfp.district(c, "4825170")
      assert d["name"] == "KATY ISD"
      assert is_list(d["upcoming_renewals"])
      assert hd(FakeAdapter.seen()).url.path == "/api/v1/districts/4825170"
    end
  end

  describe "pagination and CSV" do
    test "iterate follows pages until links.next is null" do
      first = @fixtures["contracts_page"]["body"]

      second =
        first
        |> Map.put("links", Map.put(first["links"], "next", nil))
        |> Map.put("data", [hd(@fixtures["renewals_page"]["body"]["data"])])

      c = client([json(200, first), json(200, second)])

      ids =
        c
        |> SchoolDistrictRfp.iterate("/contracts", category: "transportation", per_page: 5)
        |> Enum.map(& &1["id"])

      assert ids == ["C042379", "C042404", "C000519"]
      queries = Enum.map(FakeAdapter.seen(), & &1.url.query)

      assert queries == [
               "category=transportation&page=1&per_page=100",
               "category=transportation&page=2&per_page=100"
             ]
    end

    test "csv returns text and sets format" do
      body = @fixtures["categories_csv"]["body"]

      c =
        client([
          Req.Response.new(status: 200, body: body, headers: %{"content-type" => ["text/csv"]})
        ])

      assert {:ok, text} = SchoolDistrictRfp.csv(c, "/categories")
      assert String.starts_with?(text, "id,name,family,contracts,certificates\n")
      assert hd(FakeAdapter.seen()).url.query == "format=csv"
    end

    test "download_csv writes the header once across two pages" do
      link = local(@fixtures["contracts_csv"]["headers"]["Link"])

      page1 =
        "id,leaid,district,categories\nC042379,4812120,\"BURKBURNETT ISD\",transportation\n" <>
          "C042404,4827030,\"LEANDER ISD\",\"transportation|construction\"\n"

      page2 = "id,leaid,district,categories\nC042500,4823640,\"HOUSTON ISD\",\"multi\nline\"\n"

      c =
        client([
          Req.Response.new(
            status: 200,
            body: page1,
            headers: %{"link" => [link], "x-total-count" => ["731"]}
          ),
          Req.Response.new(status: 200, body: page2, headers: %{})
        ])

      file = Path.join(tmp_dir(), "contracts.csv")

      assert {:ok, 3} =
               SchoolDistrictRfp.download_csv(
                 c,
                 "/contracts",
                 [category: "transportation", has_amount: true],
                 file
               )

      text = File.read!(file)
      assert length(String.split(text, "id,leaid,district,categories")) == 2
      assert String.ends_with?(text, "\"multi\nline\"\n")
      [r1, r2] = FakeAdapter.seen()
      assert r1.url.query =~ "format=csv"
      assert r2.url.query =~ "page=2"
      assert r2.url.host == "sdr.test"
      assert header(r2, "x-api-key") == @key
    end
  end

  describe "errors" do
    test "400 invalid_parameter from the fixture" do
      c = client([fixture("error_400")])

      assert {:error, %InvalidRequestError{} = e} =
               SchoolDistrictRfp.contracts(c, end_from: "soon")

      assert e.status == 400
      assert e.code == "invalid_parameter"
      assert e.param == "end_from"
      assert e.request_id == "b0dd64b74e59c39a"
      assert Error.error?(e)
    end

    test "404 not_found from the fixture, bang raises" do
      c = client([fixture("error_404")])
      e = assert_raise NotFoundError, fn -> SchoolDistrictRfp.contract!(c, "C999999") end
      assert e.code == "not_found"
      assert e.message =~ "C999999"
    end

    test "status codes map to error modules" do
      for {status, code, mod} <- [
            {401, "invalid_api_key", AuthenticationError},
            {403, "key_expired", AuthenticationError},
            {405, "method_not_allowed", InvalidRequestError},
            {500, "internal_error", ServerError}
          ] do
        c = client([json(status, error_body(status, code, "x"))])
        assert {:error, %^mod{code: ^code, status: ^status} = e} = SchoolDistrictRfp.categories(c)
        refute Exception.message(e) =~ @key
      end
    end

    test "retries 429 rate_limited with Retry-After 0" do
      c =
        client([
          json(429, error_body(429, "rate_limited", "slow down"), %{"retry-after" => ["0"]}),
          fixture("categories")
        ])

      assert {:ok, cats} = SchoolDistrictRfp.categories(c)
      assert length(cats) == 23
      assert length(FakeAdapter.seen()) == 2
    end

    test "503 is retried max_retries times, then ServerError" do
      reply = json(503, error_body(503, "unavailable", "busy"), %{"retry-after" => ["0"]})
      c = client([reply, reply, reply, reply])
      assert {:error, %ServerError{code: "unavailable"}} = SchoolDistrictRfp.categories(c)
      assert length(FakeAdapter.seen()) == 3
    end

    test "daily_quota_exceeded is not retried" do
      c =
        client([
          json(429, error_body(429, "daily_quota_exceeded", "quota used"), %{
            "retry-after" => ["0"]
          }),
          fixture("categories")
        ])

      assert {:error, %RateLimitError{code: "daily_quota_exceeded", retry_after: 0}} =
               SchoolDistrictRfp.categories(c)

      assert length(FakeAdapter.seen()) == 1
    end

    test "network failures are wrapped in the base error" do
      c = client([%Req.TransportError{reason: :econnrefused}])
      assert {:error, %Error{code: "network_error"} = e} = SchoolDistrictRfp.categories(c)
      refute e.message =~ @key
    end
  end

  test "helpers" do
    assert SchoolDistrictRfp.next_link(~s(<https://x/api/v1/c?page=2>; rel="next")) ==
             "https://x/api/v1/c?page=2"

    assert SchoolDistrictRfp.next_link(~s(<https://x/a>; rel="prev")) == nil
    assert SchoolDistrictRfp.count_records("a,\"b\nc\"\nd,e") == 2
    assert Client.encode_query(a: nil) == ""
  end
end
