defmodule PrimeSieve do
  def array(size), do: Tuple.duplicate(0, size)

  def run do
    limit = 30
    sieve = array(31)

    sieve =
      Enum.reduce(2..limit, sieve, fn i, acc ->
        put_elem(acc, i, 1)
      end)

    p = 2
    sieve =
      Enum.reduce(2..5, sieve, fn p_val, acc ->
        if elem(acc, p_val) == 1 do
          mark_multiples(acc, p_val * p_val, p_val, limit)
        else
          acc
        end
      end)

    IO.puts("Primes up to 30:")
    for n <- 2..limit do
      if elem(sieve, n) == 1 do
        IO.inspect(n)
      end
    end
  end

  def mark_multiples(arr, m, step, limit) do
    Enum.reduce(0..limit, arr, fn idx, acc ->
      if idx >= m and rem(idx - m, step) == 0 do
        put_elem(acc, idx, 0)
      else
        acc
      end
    end)
  end
end

PrimeSieve.run()
