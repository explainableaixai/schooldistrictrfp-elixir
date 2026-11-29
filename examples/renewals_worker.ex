defmodule MyApp.RenewalsWorker do
  @moduledoc """
  Example GenServer: once a day, pulls contracts in one category that end within the
  next 120 days and keeps them in state for the rest of the app. Copy into your app and
  add `{MyApp.RenewalsWorker, category: "transportation"}` to your supervision tree.
  """
  use GenServer
  require Logger

  @day :timer.hours(24)

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  def upcoming, do: GenServer.call(__MODULE__, :upcoming)

  @impl true
  def init(opts) do
    state = %{
      client: SchoolDistrictRfp.new(),
      category: Keyword.fetch!(opts, :category),
      rows: []
    }

    {:ok, state, {:continue, :refresh}}
  end

  @impl true
  def handle_continue(:refresh, state), do: {:noreply, refresh(state)}

  @impl true
  def handle_info(:refresh, state), do: {:noreply, refresh(state)}

  @impl true
  def handle_call(:upcoming, _from, state), do: {:reply, state.rows, state}

  defp refresh(state) do
    Process.send_after(self(), :refresh, @day)

    try do
      rows =
        state.client
        |> SchoolDistrictRfp.iterate("/renewals", within_days: 120, category: state.category)
        |> Enum.map(
          &Map.take(&1, ["id", "district", "end_date", "amount_usd", "renewal_options"])
        )

      Logger.info("renewals refreshed: #{length(rows)} rows")
      %{state | rows: rows}
    rescue
      e in SchoolDistrictRfp.RateLimitError ->
        Logger.warning("quota reached (#{e.code}), keeping the previous rows")
        state
    end
  end
end
