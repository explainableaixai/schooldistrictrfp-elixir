# Writes every renewal for one category in the next 180 days to a CSV file.
#
#   SCHOOLDISTRICTRFP_API_KEY=... mix run examples/weekly_csv.exs erate /srv/exports
#
# Schedule it weekly with Quantum, Oban cron or the system crontab.

[category | rest] = System.argv() ++ ["transportation"]
dir = List.first(rest) || "."
file = Path.join(dir, "renewals-#{category}-#{Date.utc_today()}.csv")

client = SchoolDistrictRfp.new(timeout: 60_000)

case SchoolDistrictRfp.download_csv(
       client,
       "/renewals",
       [within_days: 180, category: category],
       file
     ) do
  {:ok, rows} -> IO.puts("#{rows} rows written to #{file}")
  {:error, error} -> IO.puts(:stderr, "export failed: #{error.code}: #{error.message}")
end
