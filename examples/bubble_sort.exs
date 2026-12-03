defmodule BubbleSort do
  def array(size), do: Tuple.duplicate(0, size)

  def run do
    arr = array(6)
    arr = put_elem(arr, 0, 64)
    arr = put_elem(arr, 1, 25)
    arr = put_elem(arr, 2, 12)
    arr = put_elem(arr, 3, 22)
    arr = put_elem(arr, 4, 11)
    arr = put_elem(arr, 5, 90)

    n = 6

    arr =
      Enum.reduce(0..(n - 2), arr, fn i, outer_arr ->
        Enum.reduce(0..(n - i - 2), outer_arr, fn j, inner_arr ->
          a = elem(inner_arr, j)
          b = elem(inner_arr, j + 1)

          if a > b do
            inner_arr = put_elem(inner_arr, j, b)
            put_elem(inner_arr, j + 1, a)
          else
            inner_arr
          end
        end)
      end)

    IO.puts("Sorted:")
    for k <- 0..5 do
      IO.inspect(elem(arr, k))
    end
  end
end

BubbleSort.run()
