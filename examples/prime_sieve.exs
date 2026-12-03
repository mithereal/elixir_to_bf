# Run: mix bf examples/prime_sieve.exs --run
limit = 30
sieve = array(31)

# Initialize all entries 2..30 to 1 (assume prime)
i = 2
while i <= limit do
  sieve[i] = 1
  i = i + 1
end

# Mark multiples of each prime p as 0
p = 2
while p * p <= limit do
  if sieve[p] == 1 do
    multiple = p * p
    while multiple <= limit do
      sieve[multiple] = 0
      multiple = multiple + p
    end
  end
  p = p + 1
end

IO.puts("Primes up to 30:")
n = 2
while n <= limit do
  if sieve[n] == 1 do
    IO.inspect(n)
  end
  n = n + 1
end
