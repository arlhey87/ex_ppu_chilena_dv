# ex_ppu_chilena_dv

Librería Elixir (módulo `ExPPU`) para validar placas patentes únicas chilenas (PPU) y calcular
su dígito verificador (DV), según el *Instructivo para validación de patentes* del Servicio de
Registro Civil e Identificación y el Decreto Supremo N° 53 de 1984 del MTT con su modificación
por el Decreto 114 de 2025.

Es un port a Elixir del paquete Node.js
[`Esteam85/patente-chilena-dv`](https://github.com/Esteam85/patente-chilena-dv) de Esteban
Contreras Tapia, a partir del fork
[`arlhey87/patente-chilena-dv`](https://github.com/arlhey87/patente-chilena-dv). Conserva sus
nombres de formato, su tabla de letras y su algoritmo, y agrega la tabla de motos con M, N y Q
del instructivo vigente, los formatos del Decreto 114, `verify/1` y `pad_moto/1`.

### Supported ppu formats ###

| Tipo      | Formato   | Ejemplo            | `format.name`    |
|-----------|-----------|--------------------|------------------|
| Auto      | `LLLL.NN` | BBBB01, FTYY33     | `autoNewFormat`  |
| Auto      | `LL.NNNN` | VF5302, AA1112     | `autoOldFormat`  |
| Moto      | `LLL.NNN` | BBB010, YZG052     | `motoNewFormat`  |
| Moto      | `LL.NNNN` | AB0123             | `motoOldFormat`  |
| Auto      | `LLLLL.N` | BBBBB1             | `auto2026Format` |
| Moto      | `LLLL.N`  | BBBB1              | `moto2026Format` |

- Las motos `LLL.NN` y `LL.NNN` se validan con el cero de relleno que usa el instructivo
  (`YZG052`, `LU0183`): `ExPPU.pad_moto/1` lo agrega antes de `validate/1`. La moto del Decreto
  114 (`LLLL.N`) nunca se rellena.
- Las motos cuya serie empieza con M, N o Q, o con Y/Z y contiene M, N o Q, usan la tabla de
  letras de la sección 4 del instructivo.
- Los carros de arrastre (`LLL` + `NNN` sin cero inicial) se rechazan.
- **Provisional:** el Decreto 114 define solo la composición de `LLLLL.N` y `LLLL.N`. Las letras
  permitidas y el DV de esos formatos aún no están publicados; se asumen las mismas letras y el
  mismo cálculo que el formato `LLLL.NN` (`@letras_decreto_114` en `lib/ex_ppu.ex`).

### Dependency Integration ###

```elixir
def deps do
  [
    {:ex_ppu_chilena_dv, git: "https://github.com/arlhey87/ex_ppu_chilena_dv"}
  ]
end
```

### Usage ###

```elixir
# Valid PPU
ExPPU.validate("FTYY33")

{:ok,
 %{
   dv: "4",
   format: %{name: "autoNewFormat", type: "LLLL.NN"},
   numbers: [4, 4, 8, 8, 3, 3],
   ppu: "FTYY33"
 }}

# Invalid PPU
ExPPU.validate("CFVTD29")

{:error, %{error: "Largo de patente inválido", ppu: "CFVTD29"}}

# validate/1 calcula el DV e ignora el digitado; verify/1 además lo compara
ExPPU.verify("BBBB01-9")  # {:ok, %{dv: "9", ...}}
ExPPU.verify("BBBB01-5")  # {:error, %{error: "Dígito verificador inválido", ppu: "BBBB01"}}

# Motos escritas sin el cero
"YZG52" |> ExPPU.pad_moto() |> ExPPU.validate()
```

### Tests ###

```bash
mix test
```

Incluye los ejemplos de DV publicados en el instructivo del Registro Civil.

### Referencias oficiales ###

Copias en [`docs/`](docs/), descargadas el 2026-11-26:

- Servicio de Registro Civil e Identificación, *Instructivo para validación de patentes*
  (versión del 2024-10-17, con la sección de motos con letras M, N y Q):
  [registrocivil.cl](https://www.registrocivil.cl/PortalOI/Manuales/ValidacionPatentes.pdf) ·
  [copia](docs/registro-civil_instructivo-validacion-patentes_2024-10-17.pdf).
- MTT, Decreto Supremo N° 53 de 1984, *Dicta normas para la placa patente única*, texto
  refundido vigente al 2026-01-16:
  [LeyChile](https://www.bcn.cl/leychile/Navegar?idNorma=133287) ·
  [copia XML](docs/mtt_decreto-53-1984_texto-refundido-bcn-2026-01-16.xml).
- MTT, Decreto N° 114 de 2025, modifica el DS 53 (formatos `LLLLL.N` y `LLLL.N`, placa verde),
  Diario Oficial del 16-01-2026, CVE 2754777:
  [diariooficial.interior.gob.cl](https://www.diariooficial.interior.gob.cl/publicaciones/2026/01/16/44350/01/2754777.pdf) ·
  [copia](docs/mtt_decreto-114-2025_diario-oficial-2026-01-16.pdf).
- BCN, Asesoría Técnica Parlamentaria, *Placas patentes de vehículos motorizados. Explicación
  del marco jurídico* (enero 2019):
  [bcn.cl](https://obtienearchivo.bcn.cl/obtienearchivo?id=repositorio%2F10221%2F26862%2F1%2FBCN_patentes_vehiculos_vf.pdf) ·
  [copia](docs/bcn_atp_placas-patentes-marco-juridico-2019.pdf).

El instructivo tiene erratas en algunos ejemplos de NV (pág. 11: `ZZZZ.99 → 999900`; pág. 15:
`NV = ND * 100 + 0nn` y `ZZZ.099 → 999000`); los DV de sus tablas de resultados son correctos y
están cubiertos por los tests.

### License ###

MIT, ver [LICENSE](LICENSE).
