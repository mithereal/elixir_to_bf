# ElixirToBF

A standalone Elixir-to-Brainfuck compiler, fast O(1) jump-table Brainfuck virtual machine (`BFInterpreter`), and Mix CLI toolchain. It translates an imperative/functional subset of Elixir—including dual-runnable `.exs` modules—into optimized Brainfuck code.

---

## Features

* **Dual-Runnable `.exs` Modules:** Unwraps `defmodule` blocks and ignores native Elixir fallback stubs (`array/1`) so examples run directly via `elixir` and compile via `mix bf`.
* **Inlined Helper Functions:** Compiles user-defined `def` functions directly onto the Brainfuck tape.
* **Loops, Conditionals & Math:** Supports `for i <- a..b`, `Enum.reduce/3`, `while`, `if/else`, `+`, `-`, `*`, `div/2`, `rem/2`, comparisons (`==`, `!=`, `>`, `<`, `>=`, `<=`), and boolean logic (`and`, `or`, `not`).
* **Tape-Resident Arrays:** Supports fixed-size arrays via `array(N)`, `elem/2`, `put_elem/3`, and `arr[i]` bracket indexing.
* **Full I/O Suite:** Supports `IO.puts/1`, single-byte `IO.write/1` & `IO.read/0`, base-10 integer printing (`IO.inspect/1`), and multi-digit decimal input parsing (`IO.gets/0`).
* **Optimizer, Debugger & Sidecar Symbols:** Recycles scratch cells, strips cancelling opcodes (`<>`, `><`, `+-`, `-+`), exports `.sym` symbol maps, and traces live tape snapshots (`--trace`).

---
---

## CLI Usage

```bash
# Run any example directly on the native Elixir VM
elixir examples/bf_showcase.exs
elixir examples/fizzbuzz.exs
elixir examples/bubble_sort.exs

# Compile and run on BFInterpreter with simulated stdin
mix bf examples/bf_showcase.exs --run --input "12\n"

# Print compilation metrics (instruction count, optimization savings, tape cells)
mix bf examples/bubble_sort.exs --stats --run

# Compile to .bf + .bf.sym symbol sidecar (or pass --no-sym)
mix bf examples/bubble_sort.exs --out bubble_sort.bf

# Step-by-step memory tape trace with variable symbol map
mix bf.run bubble_sort.bf --trace --trace-limit 25
```

---

## Running Tests

```bash
mix test
```

