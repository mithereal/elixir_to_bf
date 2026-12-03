defmodule BFShowcase do
  def array(size), do: Tuple.duplicate(0, size)

  def square(x), do: x * x

  def run do
    IO.puts("=== 1. Decimal Input (IO.gets) + Helper Function ===")
    n = IO.gets()
    IO.inspect(square(n))

    IO.puts("=== 2. Range Loop + Tape Array ===")
    arr = array(4)
    arr = put_elem(arr, 0, 10)
    arr = put_elem(arr, 1, 20)
    arr = put_elem(arr, 2, 30)
    arr = put_elem(arr, 3, 40)

    total =
      Enum.reduce(0..3, 0, fn i, acc ->
        acc + elem(arr, i)
      end)

    IO.inspect(total)

    IO.puts("=== 3. For Range Loop ===")
    for k <- 1..3 do
      IO.inspect(k * 10)
    end
  end
end

BFShowcase.run()
