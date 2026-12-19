# saralib-std 

![status](https://img.shields.io/badge/status-experimental-orange)

> **Libraries for sara, written in sara.** *Sarari* (さらり) for short.

## Layout

| Directory | Holds |
|---|---|
| `std/` | the standard library (like `racket/base`) |
| `std/lang/` | types for handling languages |
| `core/` | Core, the small language sara is lowered to (its definition and checker), and the sara front end written in sara: reading (`core.lex`, `core.parse`), name checks (`core.tidy`), the type check (`core.typing`) and lowering to Core (`core.lower`) |
| `eval/` | the evaluator for Core |
| `sara2go/` | the Go backend, written in sara: Core to a single Go file (`gen.sara`), the whole sara to Go pipeline (`compile.sara`), the Go runtime, and differential tests against isara |
| `sara2wasip3/` | the WebAssembly backend, written in sara: Core to a WASI 0.3 (Preview 3) component (`gen.sara` writes WAT, `runtime.wat` uses Wasm GC and tail calls), and differential tests against isara run with Wasmtime |

## Use

Files directly under `std/` are always there; anything else is pulled in with `use` at the top of a file (`use std.lang;`).
cotta finds this repository through the `SARALIB` environment variable:

```bash
export SARALIB=path/to/saralib-std
path/to/cotta/_build/default/stage0/isara.exe prog.sara
```

## Two kinds of arrows

```mermaid
flowchart LR
  subgraph use["uses (one way)"]
    direction LR
    core --> std
    core --> lang["std.lang"]
    lang --> std
  end
  std -. "is written in" .-> core
```

- **Solid**: "uses". Only one way; `std` never knows `core`.
- **Dashed**: "is written in". `std` is written in the language that `core` defines.

> [!TIP]
> A hand-written OCaml copy of the checker and evaluator lives in [cotta](https://github.com/sara-panna/cotta). A mistake in `std` cannot break the tool that checks it.

## Docs

Notes in Japanese: [docs/index.md](docs/index.md) (ready for GitHub Pages, not published yet).

## Related

[sara-notation](https://github.com/sara-panna/sara-notation) · [sara-lang](https://github.com/sara-panna/sara-lang) · [cotta](https://github.com/sara-panna/cotta)

## License / ライセンス

[BlueOak-1.0.0](LICENSE) © NyanRus

When you share what you made with sara, including these two lines is enough:
sara で作ったものを配るときは、この2行を添えれば大丈夫です。

```
sara-panna/cotta & saralib-std : BlueOak-1.0.0
https://blueoakcouncil.org/license/1.0.0
```
