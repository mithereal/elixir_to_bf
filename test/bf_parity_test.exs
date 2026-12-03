defmodule BFParityTest do
  use ExUnit.Case
  import ExUnit.CaptureIO

  test "IO.gets() parses multi-digit ASCII decimal input on Brainfuck tape" do
    source = """
    a = IO.gets()
    b = IO.gets()
    IO.inspect(a + b)
    """

    bf = ElixirToBF.compile(source)
    assert BFInterpreter.run(bf, "120\n45\n") == "165\n"
  end

  test "inlined def helper functions and for range loops compile cleanly" do
    source = """
    defmodule Demo do
      def add_ten(v), do: v + 10

      def main do
        for i <- 1..3 do
          IO.inspect(add_ten(i))
        end
      end
    end

    Demo.main()
    """

    bf = ElixirToBF.compile(source)
    assert BFInterpreter.run(bf) == "11\n12\n13\n"
  end

  test "examples/bf_showcase.exs runs identically in Elixir and Brainfuck" do
    elixir_out =
      capture_io("12\n", fn ->
        Code.eval_file("examples/bf_showcase.exs")
      end)

    bf_out =
      "examples/bf_showcase.exs"
      |> File.read!()
      |> ElixirToBF.compile()
      |> BFInterpreter.run("12\n")

    expected = """
    === 1. Decimal Input (IO.gets) + Helper Function ===
    144
    === 2. Range Loop + Tape Array ===
    100
    === 3. For Range Loop ===
    10
    20
    30
    """

    assert elixir_out == expected
    assert bf_out == expected
  end
end
