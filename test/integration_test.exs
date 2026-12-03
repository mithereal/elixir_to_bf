defmodule ExamplesIntegrationTest do
  use ExUnit.Case
  import ExUnit.CaptureIO

  test "examples/fizzbuzz.exs runs identically in Elixir and Brainfuck" do
    elixir_out = capture_io(fn -> Code.eval_file("examples/fizzbuzz.exs") end)
    bf_out = "examples/fizzbuzz.exs" |> File.read!() |> ElixirToBF.compile() |> BFInterpreter.run()

    expected = """
    1
    2
    Fizz
    4
    Buzz
    Fizz
    7
    8
    Fizz
    Buzz
    11
    Fizz
    13
    14
    FizzBuzz
    16
    17
    Fizz
    19
    Buzz
    """

    assert elixir_out == expected
    assert bf_out == expected
  end

  test "examples/bubble_sort.exs runs identically in Elixir and Brainfuck" do
    elixir_out = capture_io(fn -> Code.eval_file("examples/bubble_sort.exs") end)
    bf_out = "examples/bubble_sort.exs" |> File.read!() |> ElixirToBF.compile() |> BFInterpreter.run()

    expected = "Sorted:\n11\n12\n22\n25\n64\n90\n"
    assert elixir_out == expected
    assert bf_out == expected
  end

  test "examples/prime_sieve.exs runs identically in Elixir and Brainfuck" do
    elixir_out = capture_io(fn -> Code.eval_file("examples/prime_sieve.exs") end)
    bf_out = "examples/prime_sieve.exs" |> File.read!() |> ElixirToBF.compile() |> BFInterpreter.run()

    expected = "Primes up to 30:\n2\n3\n5\n7\n11\n13\n17\n19\n23\n29\n"
    assert elixir_out == expected
    assert bf_out == expected
  end
  test "examples/caesar_cipher.exs runs identically in Elixir and Brainfuck" do
    elixir_out =
      capture_io("Hello, Brainfuck!", fn ->
        Code.eval_file("examples/caesar_cipher.exs")
      end)

    bf_out =
      "examples/caesar_cipher.exs"
      |> File.read!()
      |> ElixirToBF.compile()
      |> BFInterpreter.run("Hello, Brainfuck!")

    assert elixir_out == "Khoor, Eudlqixfn!\n"
    assert bf_out == "Khoor, Eudlqixfn!\n"
  end

  test "mix bf --stats prints compilation and optimization metrics" do
    {_bf, _syms, stats} = "examples/bubble_sort.exs" |> File.read!() |> ElixirToBF.compile_with_stats()

    assert stats.raw_instructions >= stats.optimized_instructions
    assert stats.arrays == 1
    assert stats.cells_allocated > 0

    cli_out =
      capture_io(fn ->
        Mix.Tasks.Bf.run(["examples/bubble_sort.exs", "--stats"])
      end)

    assert cli_out =~ "=== Brainfuck Compilation Stats ==="
    assert cli_out =~ "Raw Instructions       : #{stats.raw_instructions}"
    assert cli_out =~ "Optimized Instructions : #{stats.optimized_instructions}"
    assert cli_out =~ "Tape Cells Allocated   : #{stats.cells_allocated}"
  end
end
