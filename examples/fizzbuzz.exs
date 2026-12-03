# Run: mix bf examples/fizzbuzz.exs --run
i = 1

while i <= 20 do
  by3 = rem(i, 3) == 0
  by5 = rem(i, 5) == 0

  if by3 and by5 do
    IO.puts("FizzBuzz")
  else
    if by3 do
      IO.puts("Fizz")
    else
      if by5 do
        IO.puts("Buzz")
      else
        IO.inspect(i)
      end
    end
  end

  i = i + 1
end
