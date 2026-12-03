# Run: mix bf examples/caesar_cipher.exs --run --input "Hello, Brainfuck!"
shift = 3
ch = IO.read()

while ch != 0 do
  out = ch

  # Uppercase A-Z (ASCII 65..90)
  if ch >= 65 and ch <= 90 do
    offset = ch - 65
    shifted = rem(offset + shift, 26)
    out = shifted + 65
  end

  # Lowercase a-z (ASCII 97..122)
  if ch >= 97 and ch <= 122 do
    offset = ch - 97
    shifted = rem(offset + shift, 26)
    out = shifted + 97
  end

  IO.write(out)
  ch = IO.read()
end

IO.puts("")
