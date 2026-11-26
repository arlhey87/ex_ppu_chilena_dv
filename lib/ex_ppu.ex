defmodule ExPPU do
  @moduledoc """
  An Elixir library to validate and format chilean PPU
  """
  alias ExPPU.LetterDV

  @doc """
  Validates ppu format
  succeed -> {:ok, 
    %{
      "dv" => "3",
      "format" => %{"name" => "motoNewFormat", "type" => "LLL.NNN"},
      "numbers" => [2, 3, 7, 0, 1, 2],
      "ppu" => "CDX012"
    }
  }
  fail -> {:error, %{error: <error>, ppu: <ppu>}}
  """
  def validate(ppu) when is_binary(ppu) do
    on_validate =
      if String.valid?(ppu),
        do: trimmed_uppercase(ppu) |> rpl(".", "") |> String.split("-"),
        else: error(ppu, :invalid_format)

    on_validate |> ppu() |> format() |> numbers() |> calculate_dv()
  end

  def validate(ppu), do: error(ppu, :invalid_format)

  @doc """
  Like `validate/1`, but also checks the DV typed after the hyphen against the one calculated
  with the Registro Civil "Instructivo para validación de patentes". `validate/1` ignores it.

  The Decreto 114 formats (`auto2026Format`, `moto2026Format`) have no official DV algorithm
  yet, so their typed DV is not checked.

      iex> ExPPU.verify("BBBB01-9") |> elem(0)
      :ok

      iex> ExPPU.verify("BBBB01-5")
      {:error, %{error: "Dígito verificador inválido", ppu: "BBBB01"}}

      iex> ExPPU.verify("BBBB01")
      {:error, %{error: "Dígito verificador no informado", ppu: "BBBB01"}}
  """
  def verify(ppu) when is_binary(ppu) do
    with {:ok, data} <- validate(ppu), do: check_dv(data, typed_dv(ppu))
  end

  def verify(ppu), do: validate(ppu)

  @provisional_formats ["auto2026Format", "moto2026Format"]
  defp check_dv(%{format: %{name: name}} = data, _typed) when name in @provisional_formats,
    do: {:ok, data}

  defp check_dv(%{ppu: ppu}, nil), do: error(ppu, :missing_dv)
  defp check_dv(%{dv: dv} = data, dv), do: {:ok, data}
  defp check_dv(%{ppu: ppu}, _typed), do: error(ppu, :invalid_dv)

  defp typed_dv(ppu) do
    case ppu |> trimmed_uppercase() |> String.split("-") do
      [_, dv | _] -> if String.trim(dv) == "", do: nil, else: String.trim(dv)
      _ -> nil
    end
  end

  @doc """
  Pads a moto written without its zero, the way the Registro Civil stores it (6 characters):
  the current moto (LLL.NN -> LLL0NN) and the old one (LL.NNN -> LL0NNN).
  Padding depends on the composition, not the length: the Decreto 114 moto (LLLL.N, 4 letters +
  1 number) has the same length and is kept as is.
  Applies the same cleanup as `validate/1` (trim, upcase, no dots, no DV) and does not validate
  letters: call `validate/1` on the result.

      iex> ExPPU.pad_moto("yzg52")
      "YZG052"

      iex> ExPPU.pad_moto("LU183")
      "LU0183"

      iex> ExPPU.pad_moto("BBBB1")
      "BBBB1"
  """
  def pad_moto(ppu) when is_binary(ppu), do: ppu |> clean() |> do_pad_moto()
  def pad_moto(ppu), do: ppu

  @moto_sin_relleno ~r/^(?:([A-Z]{3})([0-9]{2})|([A-Z]{2})([0-9]{3}))$/
  defp do_pad_moto(ppu), do: Regex.replace(@moto_sin_relleno, ppu, "\\g{1}\\g{3}0\\g{2}\\g{4}")

  defp clean(ppu), do: trimmed_uppercase(ppu) |> rpl(".", "") |> String.split("-") |> hd()

  # Populates ppu data Map...
  defp ppu({:error, _} = err), do: err
  defp ppu(["" | _]), do: error("", :empty_ppu)
  defp ppu([p | _]), do: succeed(%{}, :ppu, p)

  # Populates format data Map...
  defp format({:error, _} = err), do: err

  defp format(%{ppu: ppu} = mdata), do: String.length(ppu) |> format_by_length(mdata)

  defp format({:unformatted, %{ppu: ppu} = mdata}),
    do:
      {false, ppu, nil}
      |> is_auto_2026()
      |> is_moto_new()
      |> is_moto_old()
      |> is_auto_new()
      |> is_auto_old()
      |> is_carro_arrastre()
      |> format(mdata)

  # 5 characters is only valid for the Decreto 114 moto: the current moto must come padded.
  defp format_by_length(5, %{ppu: ppu} = mdata),
    do: {false, ppu, nil} |> is_moto_2026() |> format(mdata)

  defp format_by_length(6, mdata), do: {:unformatted, mdata} |> format()
  defp format_by_length(_length, %{ppu: ppu}), do: error(ppu, :invalid_length)

  defp format({:error, _} = err, _mdata), do: format(err)
  defp format({false, ppu, _}, _mdata), do: error(ppu, :invalid_format)
  defp format({_, _ppu, format}, mdata), do: succeed(mdata, :format, format)

  # Populates numbers data Map...
  defp numbers({:error, _} = err), do: err

  defp numbers(%{format: %{type: t}} = d) when t in ["LLL.NNN", "LLLL.NN", "LLLLL.N", "LLLL.N"] do
    mnq_start = ~r/^[MNQ][B-D,F-H,J-N,P-T,V-Z]{2}0[0-9]{2}$/
    yz_start = ~r/^[YZ][B-D,F-H,J-N,P-T,V-Z]{2}0[0-9]{2}$/

    yz_mnq? = Regex.match?(yz_start, d.ppu) && String.contains?(d.ppu, ["M", "N", "Q"])

    mnq_variant? =
      d.format.name == "motoNewFormat" && (Regex.match?(mnq_start, d.ppu) || yz_mnq?)

    correct = fn
      :error, l -> letter_dv(mnq_variant?)[l] |> String.to_integer()
      {n, _}, _l -> n
    end

    parse_n_correct = fn l -> Integer.parse(l) |> correct.(l) end

    String.graphemes(d.ppu)
    |> Enum.map(&parse_n_correct.(&1))
    |> (fn numbrs -> succeed(d, :numbers, numbrs) end).()
  end

  defp numbers(%{ppu: ppu} = d) do
    letter_dv()[String.slice(ppu, 0..1)]
    |> case do
      nil ->
        error(ppu, :invalid_letters)

      lttrs ->
        {String.graphemes(lttrs), String.graphemes(ppu) |> Enum.drop(2)}
        |> (fn {l1, l2} -> l1 ++ l2 end).()
        |> Enum.map(&String.to_integer/1)
        |> (fn numbrs -> succeed(d, :numbers, numbrs) end).()
    end
  end

  # Populates dv data Map after calculation...
  defp calculate_dv({:error, _} = err), do: err
  defp calculate_dv(%{numbers: n} = d), do: succeed(d, :dv, mod11(Enum.reverse(n))) |> to_ok()

  # Apply module 11 calculation...
  @base_serie [2, 3, 4, 5, 6, 7]
  defp mod11(values, acc \\ 0)
  defp mod11([], acc), do: rem(acc, 11) |> (fn r -> 11 - r end).() |> dv()

  defp mod11(values, acc) do
    cond do
      length(@base_serie) <= length(values) ->
        Enum.split(values, length(@base_serie))
        |> (fn {l1, tail} ->
              {Enum.zip_reduce(l1, @base_serie, acc, fn nm, bs, rs -> nm * bs + rs end), tail}
            end).()
        |> (fn {sum, tail} -> mod11(tail, sum) end).()

      true ->
        Enum.take(@base_serie, length(values))
        |> Enum.zip_reduce(values, acc, fn bs, nm, rs -> bs * nm + rs end)
        |> (fn sum -> mod11([], sum) end).()
    end
  end

  # Digito Verificador...
  defp dv(11), do: "0"
  defp dv(10), do: "K"
  defp dv(n), do: Integer.to_string(n)

  # String vars management...
  defp rpl(str, d, r), do: String.replace(str, d, r)
  defp trimmed_uppercase(str), do: String.trim(str) |> String.upcase()

  # Error/Succeed data maps...
  defp error(ppu, err), do: {:error, %{error: message(err), ppu: ppu}}
  defp succeed(mdata, key, data), do: Map.put(mdata, key, data)

  # Creates a Monad ok tuple...
  defp to_ok(whatever), do: {:ok, whatever}

  # Decreto 114 de 2025 (MTT, Diario Oficial 16-01-2026, docs/): 5 letters + 1 number (auto) and
  # 4 letters + 1 number (moto). Neither the decree nor the Registro Civil instructivo defines the
  # allowed letters or the DV algorithm yet. Provisional: same letters as the current auto format
  # (the instructivo's 18 consonants) and the same DV calculation; `verify/1` does not check a
  # typed DV for these formats. Change only this constant if the Registro Civil publishes others.
  @letras_decreto_114 "B-DF-HJ-LPR-TV-Z"

  @auto_2026 Regex.compile!("^[#{@letras_decreto_114}]{5}[0-9]$")
  # Format XXXXX1 (always first in the 6-character chain)
  defp is_auto_2026({false, ppu, _}),
    do: @auto_2026 |> do_match(ppu, variables().auto_2026_format)

  @moto_2026 Regex.compile!("^[#{@letras_decreto_114}]{4}[0-9]$")
  # Format XXXX1, stored without padding (the only 5-character format)
  defp is_moto_2026({false, ppu, _}),
    do: @moto_2026 |> do_match(ppu, variables().moto_2026_format)

  @moto_new ~r/^[MNQ][B-D,F-H,J-N,P-T,V-Z]{2}0[0-9]{2}$|^[YZ][B-D,F-H,J-N,P-T,V-Z]{2}0[0-9]{2}$|^[B-D,F-H,J-L,P,R-T,V-Z]{3}0[0-9]{2}$/
  # Formats XXX011
  defp is_moto_new({false, ppu, _}), do: @moto_new |> do_match(ppu, variables().moto_new_format)
  defp is_moto_new(whatever), do: whatever

  @moto_old ~r/^[A-Z]{2}0[0-9]{3}$|^[A-Z]{2}[0-9]{3}$/
  # Format XX0111 / XX111 / XXX011 / XXX11
  defp is_moto_old({false, ppu, _}), do: @moto_old |> do_match(ppu, variables().moto_old_format)
  defp is_moto_old(whatever), do: whatever

  @auto_new ~r/^[B-D,F-H,J-L,P,R-T,V-Z]{2}[\-\. ]?[B-D,F-H,J-L,P,R-T,V-Z]{2}[\.\- ]?[0-9]{2}$/
  # Format XXXX11
  defp is_auto_new({false, ppu, _}), do: @auto_new |> do_match(ppu, variables().auto_new_format)
  defp is_auto_new(whatever), do: whatever

  @auto_old ~r/^[A-Z]{2}[\.\- ]?[0-9]{2}[\.\- ]?[0-9]{2}$/
  # Format XX1111
  defp is_auto_old({false, ppu, _}), do: @auto_old |> do_match(ppu, variables().auto_old_format)
  defp is_auto_old(whatever), do: whatever

  @carro_arrastre ~r/^[A-Z]{3}[1-9]{1}[0-9]{2}$/
  # Format XXX111
  defp is_carro_arrastre({false, ppu, _}) do
    case do_match(@carro_arrastre, ppu, nil) do
      {true, p, _} -> error(p, :carro_arrastre)
      r -> r
    end
  end

  defp is_carro_arrastre(whatever), do: whatever

  # Proceed to match defined regexp...
  defp do_match(regexp, ppu, format), do: {Regex.match?(regexp, ppu), ppu, format}

  # Module messages...
  defp message(key),
    do:
      %{
        empty_ppu: "Valor de patente vacío",
        invalid_format: "Formato de patente inválido",
        invalid_length: "Largo de patente inválido",
        invalid_letters: "Letras de patente de auto antiguo inválidas",
        carro_arrastre: "Patente de tipo de vehículo no permitido (Carro de Arrastre)",
        missing_dv: "Dígito verificador no informado",
        invalid_dv: "Dígito verificador inválido"
      }
      |> Map.get(key, key)

  # Module static variables...
  defp variables(),
    do: %{
      valid_letters: "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
      auto_2026_format: %{
        name: "auto2026Format",
        type: "LLLLL.N"
      },
      moto_2026_format: %{
        name: "moto2026Format",
        type: "LLLL.N"
      },
      moto_new_format: %{
        name: "motoNewFormat",
        type: "LLL.NNN"
      },
      moto_old_format: %{
        name: "motoOldFormat",
        type: "LL.NNNN"
      },
      auto_new_format: %{
        name: "autoNewFormat",
        type: "LLLL.NN"
      },
      auto_old_format: %{
        name: "autoOldFormat",
        type: "LL.NNNN"
      },
      carro_arrastre_format: %{
        name: "carroArrastreFormat",
        type: "LLL.NNN"
      }
    }

  # Ppu dv letter-number match map...
  defp letter_dv(mnq \\ false), do: LetterDV.values(mnq)
end
