defmodule CaesarCipher do
  def read_byte do
    case IO.binread(:stdio, 1) do
      :eof -> 0
      {:error, _} -> 0
      <<b>> -> b
    end
  end

  def shift_char(ch, shift) do
    out = ch

    out =
      if ch >= 65 and ch <= 90 do
        rem(ch - 65 + shift, 26) + 65
      else
        out
      end

    if ch >= 97 and ch <= 122 do
      rem(ch - 97 + shift, 26) + 97
    else
      out
    end
  end

  # Pure Elixir loop replacement for `while ch != 0` inside CaesarCipher.run/0:
  def run do
    shift = 3
    ch = read_byte()

    Enum.reduce(0..255, ch, fn _, curr ->
      if curr != 0 do
        IO.write(<<shift_char(curr, shift)>>)
        read_byte()
      else
        0
      end
    end)

    IO.puts("")
  end


CaesarCipher.run()
