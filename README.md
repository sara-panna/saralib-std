# saralib-std

Libraries for **sara**, written in sara (`.sara`), for sara.
Called *sarari* (さらり) for short.

```
saralib-std/
  std/    the standard library (like racket/base); std/lang holds types for handling languages
  core/   the definition and checking of Core, the small language sara is lowered to
  eval/   the evaluator for Core
```

`std` is used by `core`, never the other way round. `std` itself is written in the language that `core` defines.
The reference copy of the evaluator and checker is written by hand in OCaml (in [cotta](https://github.com/sara-panna/cotta)), so a mistake in `std` cannot break the tool that checks it.

Early and experimental. The notes are in Japanese: [docs/index.md](docs/index.md) (set up for GitHub Pages, not published yet).

## Related

- [sara-notation](https://github.com/sara-panna/sara-notation): the notation, design thoughts
- [sara-lang](https://github.com/sara-panna/sara-lang): the language specification
- [cotta](https://github.com/sara-panna/cotta): interpreter and compilers
