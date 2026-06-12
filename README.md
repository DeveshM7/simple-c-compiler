# scc — a simple C compiler

`scc` is a small compiler for a subset of C. It is built with a
[Flex](https://github.com/westes/flex) lexer and a
[Bison](https://www.gnu.org/software/bison/) (Yacc) grammar, and it emits
**x86-64 assembly** (AT&T syntax, System V AMD64 calling convention) directly as
each grammar rule reduces — there is no separate intermediate representation.
The generated `.s` file is then assembled and linked with the system assembler
(`gcc`) into a native executable.

```
  source.c ──▶ [ flex lexer ] ──▶ tokens ──▶ [ bison parser ]
                                                   │  emits as it parses
                                                   ▼
                                              source.s  ──▶ gcc ──▶ a.out
```

## The language

A C-like language with enough to write real programs (the `tests/` directory
includes bubble sort, quicksort, factorial, and an N-Queens solver):

- **Types:** `long`, `long*`, `char*`, `char**`, `void`
- **Global and local variables**
- **Functions** with parameters, passed in registers
- **Control flow:** `if` / `else`, `while`, `do … while`, `for`,
  `break`, `continue`, `return`
- **Operators:**
  - Arithmetic: `+`  `-`  `*`  `/`  `%`
  - Comparison: `==`  `!=`  `<`  `>`  `<=`  `>=`
  - Logical: `&&`  `||`
  - Assignment: `=`
  - Address-of / dereference and array indexing (`a[i]`)
- **Literals:** integer and string constants
- **Calls into libc**, e.g. `printf`

Example (`w.c`):

```c
long i;

void main()
{
	i = 4;
	while (i) {
		printf("i=%d\n", i);
		i = i - 1;
	}
}
```

## How it works

Code generation is single-pass and stack-machine-like, mapped onto a fixed pool
of callee-saved registers:

- **Expression evaluation** uses a small register stack
  (`rbx, r10, r13, r14, r15`); each sub-expression pushes its result, and
  binary operators pop two and push one.
- **Function arguments** are marshalled into the System V argument registers
  (`rdi, rsi, rdx, rcx, r8, r9`) before each `call`.
- **Symbol tables** track globals (emitted as `.comm`), locals (frame-relative),
  and string literals (emitted in `.data`).
- **Control flow** emits uniquely-numbered labels (`while_start_N`,
  `while_end_N`, `continue_N`, …) for branches and loops.

All of this lives in `simple.y`, where each grammar action `fprintf`s the
corresponding assembly.

## Files

| File | Purpose |
|------|---------|
| `simple.l` | Flex lexer — keywords, identifiers, constants, operators. |
| `simple.y` | Bison grammar + x86-64 code generator. |
| `Makefile` | Builds `scc` from the lexer and grammar. |
| `w.c` | A small sample program. |
| `tests/` | 34 sample programs and a differential test driver. |

## Build

Requires **Flex**, **Bison** (or Yacc), and **gcc**.

```sh
make
```

### macOS note

macOS ships a Bison too old for this grammar and aliases `yacc` to a broken
stub. Install a modern Bison and point `make` at it:

```sh
brew install bison
make YACC="$(brew --prefix bison)/bin/bison -y"
```

Note that `scc` itself builds and runs on macOS and will emit assembly, but the
**generated code targets x86-64 Linux** (it uses absolute addressing and the
Linux/System V ABI). To assemble and run the output, use a Linux x86-64 host
(see the test driver, which links with `gcc -static`).

## Usage

```sh
./scc program.c      # produces program.s
gcc -static -o program program.s
./program
```

## Tests

The `tests/` directory contains 34 programs and a driver that compiles each one
with **both `scc` and `gcc`**, runs both binaries, and diffs their output — a
differential test against a reference compiler. On an x86-64 Linux host:

```sh
cd tests
./testall
```

## License

[MIT](LICENSE) © Devesh Maheshwari
