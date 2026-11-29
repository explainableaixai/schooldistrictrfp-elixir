# One-screen briefing for a district by NCES ID.
#
#   SCHOOLDISTRICTRFP_API_KEY=... mix run examples/district_briefing.exs 4825170

leaid = List.first(System.argv()) || "4825170"
client = SchoolDistrictRfp.new()

case SchoolDistrictRfp.district(client, leaid) do
  {:ok, d} ->
    IO.puts("#{d["name"]}, #{d["state"]}  enrollment #{d["enrollment"]}")
    IO.puts("#{d["contracts"]} contract items, #{d["certificates"]} Form 1295 certificates")

    for c <- d["top_categories"] || [], do: IO.puts("  #{c["category"]}: #{c["contracts"]}")

    IO.puts("Ending soonest:")

    for r <- d["upcoming_renewals"] || [],
        do:
          IO.puts("  #{r["id"]}  #{r["end_date"]}  #{r["amount_text"]}  #{r["renewal_options"]}")

  {:error, %SchoolDistrictRfp.NotFoundError{}} ->
    IO.puts(:stderr, "no district #{leaid}")

  {:error, error} ->
    IO.puts(:stderr, "#{error.code}: #{error.message}")
end
