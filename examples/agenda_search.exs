# Prints agenda items from the last 30 days in one state that contain every word given.
#
#   SCHOOLDISTRICTRFP_API_KEY=... mix run examples/agenda_search.exs OH "school safety"

[state, words] =
  case System.argv() do
    [s, w | _] -> [s, w]
    [s] -> [s, "cybersecurity"]
    [] -> ["TX", "cybersecurity"]
  end

client = SchoolDistrictRfp.new()

count =
  client
  |> SchoolDistrictRfp.iterate("/agenda-items",
    state: state,
    q: words,
    from: Date.add(Date.utc_today(), -30)
  )
  |> Stream.each(fn item ->
    IO.puts("#{item["date"]}  #{String.pad_trailing(item["district"], 28)}  #{item["title"]}")
  end)
  |> Enum.count()

IO.puts("#{count} matching agenda items")
