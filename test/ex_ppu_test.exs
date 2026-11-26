defmodule ExPPUTest do
  use ExUnit.Case, async: true
  doctest ExPPU

  defp ok(ppu), do: {:ok, _} = ExPPU.validate(ppu)
  defp format_name(ppu), do: ok(ppu) |> elem(1) |> get_in([:format, :name])
  defp dv(ppu), do: ok(ppu) |> elem(1) |> Map.get(:dv)
  defp error(ppu), do: {:error, %{error: _}} = ExPPU.validate(ppu)
  defp error_message(ppu), do: error(ppu) |> elem(1) |> Map.get(:error)

  describe "los seis formatos" do
    test "auto Decreto 114 (LLLLL.N)" do
      assert format_name("BBBBB1") == "auto2026Format"
      assert format_name("klwsd7") == "auto2026Format"
      assert ok("BBBBB1") |> elem(1) |> get_in([:format, :type]) == "LLLLL.N"
    end

    test "moto Decreto 114 (LLLL.N) se valida y queda sin relleno" do
      assert {:ok, %{ppu: "BBBB1", format: %{name: "moto2026Format", type: "LLLL.N"}}} =
               ExPPU.validate("BBBB1")

      assert format_name("PZXR5") == "moto2026Format"
    end

    test "auto vigente (LLLL.NN)" do
      assert format_name("FTYY33") == "autoNewFormat"
      assert format_name("BBBB10") == "autoNewFormat"
    end

    test "auto antiguo (LL.NNNN)" do
      assert format_name("AB1234") == "autoOldFormat"
    end

    test "moto vigente con relleno (LLL.NNN)" do
      assert format_name("YZG052") == "motoNewFormat"
      assert format_name("CDX012") == "motoNewFormat"
    end

    test "moto antigua con relleno (LL.0NNN)" do
      assert format_name("AB0123") == "motoOldFormat"
    end
  end

  describe "dígito verificador" do
    test "formatos nuevos usan la misma tabla de letras y módulo 11" do
      assert dv("BBBBB1") == "6"
      assert dv("KLWSD7") == "1"
      assert dv("GHJKL0") == "0"
      assert dv("BBBB1") == "2"
      assert dv("PZXR5") == "K"
      assert dv("ZZZZ9") == "7"
    end

    test "regresión de formatos vigentes y antiguos" do
      assert dv("FTYY33") == "4"
      assert dv("BBBB10") == "8"
      assert dv("YZG052") == "0"
      assert dv("CDX012") == "3"
      assert dv("AB0123") == "2"
      assert dv("AB1234") == "K"
    end

    test "acepta la patente con separadores y con DV" do
      assert {:ok, %{ppu: "BBBBB1", dv: "6"}} = ExPPU.validate(" bb.bbb1-6 ")
      assert {:ok, %{ppu: "BBBB1"}} = ExPPU.validate("BBBB1-2")
    end

    test "validate/1 ignora el DV digitado" do
      assert {:ok, %{ppu: "BBBBB1", dv: "6"}} = ExPPU.validate("BBBBB1-9")
      assert {:ok, %{ppu: "BBBB01", dv: "9"}} = ExPPU.validate("BBBB01-5")
    end

    # Ejemplos del "Instructivo para validación de patentes" (docs/), págs. 13, 16 y 19.
    test "ejemplos oficiales del Registro Civil" do
      for {ppu, esperado} <- [
            {"BBBB01", "9"},
            {"BBBC01", "5"},
            {"BBBR01", "5"},
            {"BBBZ01", "K"},
            {"BBCB01", "4"},
            {"ZZZZ99", "K"},
            {"BBC011", "5"},
            {"BBZ011", "3"},
            {"YYN055", "5"},
            {"ZBQ010", "5"}
          ] do
        assert dv(ppu) == esperado, ppu
      end
    end
  end

  describe "verify/1" do
    test "acepta el DV correcto, también en minúscula y con separadores" do
      assert {:ok, %{ppu: "BBBZ01", dv: "K"}} = ExPPU.verify(" bb.bz01-k ")
      assert {:ok, %{ppu: "AB1234"}} = ExPPU.verify("AB1234-K")
    end

    test "rechaza un DV distinto del calculado" do
      assert {:error, %{error: "Dígito verificador inválido", ppu: "YYN055"}} =
               ExPPU.verify("YYN055-4")
    end

    test "exige el DV" do
      for ppu <- ["BBBB01", "BBBB01-", "BBBB01- "] do
        assert {:error, %{error: "Dígito verificador no informado"}} = ExPPU.verify(ppu), ppu
      end
    end

    test "no verifica el DV provisional de los formatos del Decreto 114" do
      assert {:ok, %{ppu: "BBBBB1", dv: "6"}} = ExPPU.verify("BBBBB1-9")
      assert {:ok, %{ppu: "BBBB1"}} = ExPPU.verify("BBBB1")
    end

    test "propaga los errores de validate/1" do
      assert ExPPU.verify("CFVTD29-1") == ExPPU.validate("CFVTD29")
      assert {:error, _} = ExPPU.verify(nil)
    end
  end

  describe "inválidos de mismo largo" do
    test "6 caracteres" do
      for ppu <- ~w(BBBBBB BBBB1B ABCDE1 BBBAB1 BB12BB 123456 BBB1B1) do
        assert {:error, _} = ExPPU.validate(ppu), ppu
      end
    end

    test "5 caracteres" do
      for ppu <- ~w(BBBBB BBB1B BBB12 AB123 AEIO1 BBBQ1 12345 BB1B1) do
        assert {:error, _} = ExPPU.validate(ppu), ppu
      end
    end

    test "5 letras + 2 números es largo inválido" do
      assert error_message("BBBBB12") == "Largo de patente inválido"
    end

    test "la moto vigente sin relleno sigue rechazándose" do
      assert error_message("YZG52") == "Formato de patente inválido"
    end

    test "carro de arrastre sigue rechazado" do
      assert error_message("BBB123") =~ "Carro de Arrastre"
    end

    test "vacío, largo y tipo inválido" do
      assert error_message("") == "Valor de patente vacío"
      assert error_message("CFVTD29") == "Largo de patente inválido"
      assert error_message("BBB") == "Largo de patente inválido"
      assert {:error, _} = ExPPU.validate(123)
    end
  end

  describe "pad_moto/1" do
    test "rellena la moto vigente (3 letras + 2 números)" do
      assert ExPPU.pad_moto("YZG52") == "YZG052"
      assert ExPPU.pad_moto(" yz.g52-0 ") == "YZG052"
    end

    test "rellena la moto antigua (2 letras + 3 números) y la valida como moto antigua" do
      assert ExPPU.pad_moto("LU183") == "LU0183"
      assert ExPPU.pad_moto(" lu.183-k ") == "LU0183"

      assert {:ok, %{ppu: "LU0183", format: %{name: "motoOldFormat"}}} =
               "LU183" |> ExPPU.pad_moto() |> ExPPU.validate()
    end

    test "la moto antigua con y sin cero queda igual" do
      assert ExPPU.pad_moto("LU183") == ExPPU.pad_moto("LU0183")
    end

    test "no rellena la moto nueva, las motos ya rellenas ni los autos" do
      for ppu <- ~w(BBBB1 BBBBB1 BBBB10 AB1234 YZG052 LU0183 AB12 ABCD123) do
        assert ExPPU.pad_moto(ppu) == ppu
      end
    end

    test "lo que no es texto pasa igual" do
      assert ExPPU.pad_moto(nil) == nil
    end
  end
end
