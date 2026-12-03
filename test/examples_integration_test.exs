defmodule ExamplesIntegrationTest do
  use ExUnit.Case

  test "examples/fizzbuzz.exs prints FizzBuzz 1..20" do
    bf = "examples/fizzbuzz.exs" |> File.read!() |> ElixirToBF.compile()
    output = BFInterpreter.run(bf)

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

    assert output == expected
  end

  test "examples/bubble_sort.exs sorts the 6-element array" do
    bf = "examples/bubble_sort.exs" |> File.read!() |> ElixirToBF.compile()
    assert BFInterpreter.run(bf) == "Sorted:\n11\n12\n22\n25\n64\n90\n"
  end

  test "examples/prime_sieve.exs finds all primes up to 30" do
    bf = "examples/prime_sieve.exs" |> File.read!() |> ElixirToBF.compile()
    expected = "Primes up to 30:\n2\n3\n5\n7\n11\n13\n17\n19\n23\n29\n"
    assert BFInterpreter.run(bf) == expected
  end

  test "examples/caesar_cipher.exs shifts stdin text by ROT3" do
    bf = "examples/caesar_cipher.exs" |> File.read!() |> ElixirToBF.compile()
    assert BFInterpreter.run(bf, "Hello, Brainfuck!") == "Khoor, Eudlqixfn!\n"
  end
end
