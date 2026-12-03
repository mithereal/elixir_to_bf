# Run: mix bf examples/bubble_sort.exs --run
arr = array(6)
arr[0] = 64
arr[1] = 25
arr[2] = 12
arr[3] = 22
arr[4] = 11
arr[5] = 90

n = 6
i = 0

while i < n - 1 do
  j = 0
  while j < n - i - 1 do
    a = arr[j]
    b = arr[j + 1]

    if a > b do
      arr[j] = b
      arr[j + 1] = a
    end

    j = j + 1
  end
  i = i + 1
end

IO.puts("Sorted:")
k = 0
while k < n do
  IO.inspect(arr[k])
  k = k + 1
end
