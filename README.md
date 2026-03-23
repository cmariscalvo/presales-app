## Foundry

**Foundry is a blazing fast, portable and modular toolkit for Ethereum application development written in Rust.**

Foundry consists of:

- **Forge**: Ethereum testing framework (like Truffle, Hardhat and DappTools).
- **Cast**: Swiss army knife for interacting with EVM smart contracts, sending transactions and getting chain data.
- **Anvil**: Local Ethereum node, akin to Ganache, Hardhat Network.
- **Chisel**: Fast, utilitarian, and verbose solidity REPL.

## Documentation

https://book.getfoundry.sh/

## Usage

### Build

```shell
# Presale (Foundry)

Este repositorio es un ejemplo de una venta previa (presale) en Solidity con tests escritos usando Foundry (Forge).
Incluye lógica para aceptar pagos en Ether y en tokens ERC20, fases configurables y mecanismos de claim y retiro.

## Qué hay en este repositorio

- `src/Presale.sol` — Contrato principal de la presale.
- `src/PresaleToken.sol` — Token usado para repartir tras el claim (contrato de ejemplo).
- `test/Presale.t.sol` — Suite de tests con `forge-std/Test.sol`, mocks y múltiples contratos de test.
- `foundry.toml`, `remappings.txt`, `lib/` — configuración y dependencias de Foundry.

## Requisitos

- Foundry (forge, cast, anvil). Instálalo con:

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup
```

Abre una nueva terminal o recarga tu shell para que `forge` y `anvil` estén en PATH.

## Ejecutar tests

Comandos útiles (ejecutar desde la raíz del proyecto):

```bash
# Ejecutar todos los tests
forge test

# Ejecutar tests con salida detallada
forge test -vvv

# Ejecutar sólo un contrato de tests
forge test --match-contract PresaleBuyOthersTests -vvv

# Ejecutar un archivo de tests específico
forge test --match-path test/Presale.t.sol -vvv
```

Si faltan dependencias ejecuta `forge install`.

## Estructura de tests y mocks

Los tests usan `forge-std` y los cheatcodes `vm.*` (p. ej. `vm.warp`, `vm.prank`, `vm.deal`, `vm.expectRevert`, `vm.expectEmit`).

En `test/Presale.t.sol` encontrarás:
- `MockAggregator` — mock del oracle de precios.
- `MockERC20` — token ERC20 con `decimals()` configurable.
- `PresaleTest` — harness base con `setUp()`.
- Suites: `PresaleCheckPhaseTests`, `PresaleWithdrawTests`, `PresaleBuyOthersTests`.

## Observaciones y comportamiento conocido

Durante la revisión se detectaron algunas particularidades en `src/Presale.sol`. Los tests actuales se adaptan al comportamiento existente (no corrigen el contrato). Resumen:

1. buyTokensWithOthers — manejo de decimales
	- Actualmente el contrato multiplica por `ERC20(...).decimals()` (el número 6, 18, etc.) en lugar de por `10 ** decimals`.
	- Esto provoca cantidades incorrectas al transferir tokens estables.
	- Recomendación: usar `uint256(10) ** uint256(decimals)` para convertir a unidades base.

2. buyTokensWithEther — precisión
	- Hay margen de mejora en la aritmética para evitar pérdida por divisiones tempranas (mejor multiplicar antes de dividir para mantener precisión en enteros).

3. checkPresalePhase()
	- El compilador advierte sobre rutas de retorno sin valores explícitos (advertencia de variables de retorno no asignadas). No rompe tests pero conviene limpiar.

Si quieres, puedo:
- aplicar los fixes sugeridos al contrato y actualizar los tests (PR/patch), o
- mantener el contrato y dejar los tests que verifican el comportamiento actual.

## Depuración y logs

- Usa `console.log` desde `forge-std/console.sol` en tus tests para imprimir valores.
- Para repetir sólo los tests fallidos puedes usar `forge test --rerun`.

## Contribuir

- Crea un branch, añade tests para cambios en la lógica y abre un PR.
- Asegúrate de que `forge test` pase antes de abrir PR.

## License

Los archivos incluyen etiquetas SPDX (MIT en tests). Revisa las cabeceras de cada fichero para confirmar la licencia.

---

Si quieres que añada más secciones (diagramas, ejemplos de uso, o un CHANGELOG), o que aplique las correcciones al contrato y actualice los tests, dime cuál prefieres y lo hago.
