defmodule SchoolDistrictRfp.MixProject do
  use Mix.Project

  @version "1.0.0"
  @source_url "https://github.com/explainableaixai/schooldistrictrfp-elixir"

  def project do
    [
      app: :schooldistrictrfp,
      version: @version,
      elixir: "~> 1.13",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: description(),
      package: package(),
      name: "SchoolDistrictRfp",
      source_url: @source_url,
      homepage_url: "https://www.schooldistrictrfp.com/api/",
      docs: [main: "readme", extras: ["README.md", "CHANGELOG.md"], source_ref: "v#{@version}"]
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp deps do
    [
      {:req, "~> 0.4"},
      {:jason, "~> 1.4"},
      {:ex_doc, "~> 0.31", only: :dev, runtime: false}
    ]
  end

  defp description do
    "Elixir client for the SchoolDistrictRFP.com REST API with school district contract " <>
      "items, renewals, Texas Form 1295 certificates, suppliers and board meeting agendas."
  end

  defp package do
    [
      name: "schooldistrictrfp",
      licenses: ["MIT"],
      maintainers: ["Alpha Quantum"],
      files: ~w(lib examples mix.exs .formatter.exs README.md LICENSE CHANGELOG.md),
      links: %{
        "Homepage" => "https://www.schooldistrictrfp.com/api/",
        "GitHub" => @source_url,
        "Changelog" => "#{@source_url}/blob/main/CHANGELOG.md",
        "Issues" => "#{@source_url}/issues"
      }
      # Keywords: school-district, k12, rfp, government-contracts, procurement,
      # public-procurement, contract-renewals, education, sales-intelligence, bids, texas,
      # form-1295, api-client, rest-api
    ]
  end
end
