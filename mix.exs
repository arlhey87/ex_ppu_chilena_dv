defmodule ExPPU.Mixfile do
  use Mix.Project

  def project do
    [
      app: :ex_ppu_chilena_dv,
      version: "0.1.0",
      elixir: "~> 1.10",
      deps: deps(),
      name: "ExPPU",
      description:
        "Validación de placas patentes chilenas (PPU) y cálculo de su dígito verificador. " <>
          "Port a Elixir de Esteam85/patente-chilena-dv.",
      source_url: "https://github.com/arlhey87/ex_ppu_chilena_dv",
      package: package()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    []
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:ex_doc, "~> 0.26", only: :docs}
    ]
  end

  defp package do
    [
      maintainers: ["Arlhey Herrera Mendoza"],
      licenses: ["MIT"],
      links: %{
        "GitHub" => "https://github.com/arlhey87/ex_ppu_chilena_dv",
        "Original (Node.js)" => "https://github.com/Esteam85/patente-chilena-dv"
      },
      files: ~w(lib mix.exs README.md LICENSE)
    ]
  end
end
