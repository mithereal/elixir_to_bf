# ElixirToBF

An Elixir-to-Brainfuck compiler, fast O(1) jump-table Brainfuck virtual machine, and Mix CLI toolchain. It translates an imperative subset of Elixir syntax—including nested arithmetic, boolean logic, conditionals, `while` loops, and fixed-size arrays—into optimized Brainfuck code.

## Features

* **Turing-Complete Elixir Subset:** Compiles variables, nested expressions, `if/else` branching, and `while` loops using Elixir's native AST (`Code.string_to_quoted!/1`).
* **Full Arithmetic & Logic:** Supports `+`, `-`, `*`, `div/2`, `rem/2`, comparisons (`==`, `!=`, `>`, `<`, `>=`, `<=`), and boolean operators (`and`, `or`, `not`).
* **Tape-Resident Dynamic Arrays:** Allocates contiguous memory blocks (`arr = array(N)`) supporting runtime-indexed reads (`arr[i]`) and writes (`arr[i] = val`).
* **Smart Memory & Peephole Optimizer:** Recycles temporary scratch cells automatically (`with_temp/2`) to prevent tape bloat and strips redundant instruction pairs (`<>`, `><`, `+-`, `-+`, `[-][-]`).
* **Built-in Brainfuck VM (`BFInterpreter`):** Executes Brainfuck with 8-bit wrapping cells (`0..255`), pre-computed bracket jump tables, simulated `stdin`, and infinite-loop step protection.
* **Mix CLI Integration:** Compile, pretty-print (80-column wrapping), and run programs directly from the terminal via `mix bf` and `mix bf.run`.

---

## Project Structure

```text
├── lib/
│   ├── elixir_to_bf.ex          # AST compiler, tape algorithms, and peephole optimizer
│   ├── bf_interpreter.ex        # Fast O(1) jump-table Brainfuck virtual machine
│   └── mix/
│       └── tasks/
│           ├── bf.ex            # `mix bf` compiler & runner task
│           └── bf.run.ex        # `mix bf.run` direct .bf executor task
└── test/
    └── elixir_to_bf_test.exs    # ExUnit test suite (FizzBuzz, Bubble Sort, Prime Sieve)
```

---

## Supported Elixir Syntax

| Category | Supported Syntax | Notes |
| :--- | :--- | :--- |
| **Variables** | `x = 42`, `x = y` | Integers wrap at 8 bits (`0..255`). |
| **Arithmetic** | `+`, `-`, `*`, `div(a, b)`, `rem(a, b)` | Supports arbitrary expression nesting. |
| **Comparisons** | `==`, `!=`, `>`, `<`, `>=`, `<=` | Evaluates to `1` (true) or `0` (false). |
| **Boolean Logic** | `and`, `or`, `not`, `!` | Short-circuit safe tape evaluation. |
| **Control Flow** | `if cond do ... else ... end` | `else` block is optional. |
| **Loops** | `while cond do ... end` | Loops while condition evaluates to non-zero. |
| **Arrays** | `arr = array(5)`, `arr[i] = val`, `x = arr[i]` | `0`-indexed fixed-size tape allocation. |
| **Output** | `IO.puts("Hi")`, `IO.write(x)`, `IO.inspect(x)` | `IO.inspect/1` prints base-10 integers (`0..255`). |
| **Input** | `x = IO.read()` | Reads a single ASCII byte (`0` on EOF). |

---

## Usage

### 1. Using the Mix CLI

**Compile an Elixir script and print formatted Brainfuck to stdout:**
```bash
mix bf examples/fizzbuzz.exs
```

**Compile to a `.bf` file and execute immediately:**
```bash
mix bf examples/fizzbuzz.exs --out fizzbuzz.bf --run
```

**Run with simulated standard input (`IO.read()`):**
```bash
mix bf examples/echo.exs --run --input "A"
```

**Disable 80-column line wrapping:**
```bash
mix bf examples/fizzbuzz.exs --no-pretty
```

**Execute an existing `.bf` file directly:**
```bash
mix bf.run fizzbuzz.bf --input "hello"
```

### 2. Programmatic Usage in Elixir

```elixir
source = """
n = 5
fact = 1

while n > 1 do
  fact = fact * n
  n = n - 1
end

IO.inspect(fact)
"""

# Compile Elixir source to optimized Brainfuck
bf_code = ElixirToBF.compile(source, format: true)

# Execute on the built-in VM
output = BFInterpreter.run(bf_code)
# => "120\n"
```

---

## Examples 

mix bf examples/fizzbuzz.exs --run
mix bf examples/bubble_sort.exs --run
mix bf examples/prime_sieve.exs --run
mix bf examples/caesar_cipher.exs --run --input "Hello, BF!"

mix bf examples/bubble_sort.exs --trace --trace-limit 25
mix bf examples/caesar_cipher.exs --out caesar.bf --trace --input "Hi"

# Default (emits program.bf + program.bf.sym)
mix bf examples/fizzbuzz.exs --out program.bf

# Standalone mode (emits only program.bf)
mix bf examples/fizzbuzz.exs --out program.bf --no-sym


---

## Running Tests

Run the ExUnit test suite to verify FizzBuzz, Bubble Sort, and Prime Number generation on the Brainfuck VM:

```bash
mix test
```

## Limitations

* **8-Bit Cell Arithmetic:** All variables and array elements store unsigned 8-bit integers (`0..255`). Values outside this range wrap modulo 256.
* **Static Array Sizes:** Array sizes must be positive integer literals at compile time (`array(10)`), though read/write indices (`arr[i]`) are evaluated dynamically at runtime.
* **Execution Step Limit:** `BFInterpreter.run/3` defaults to `max_steps: 5_000_000` to guard against accidental infinite loops. Pass `max_steps: :infinity` or a higher integer for long-running programs.
