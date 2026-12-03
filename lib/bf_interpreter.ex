defmodule BFInterpreter do
  @moduledoc """
  Fast O(1) jump-table Brainfuck virtual machine with 8-bit wrapping cells
  and optional step-by-step memory tape tracing.
  """

  def run(code, input \\ "", opts \\ []) do
    max_steps = Keyword.get(opts, :max_steps, 5_000_000)
    trace? = Keyword.get(opts, :trace, false)
    trace_limit = Keyword.get(opts, :trace_limit, 200)
    symbols = Keyword.get(opts, :symbols, %{})

    if trace? and map_size(symbols) > 0 do
      print_symbol_map(symbols)
    end

    instructions =
      code
      |> String.graphemes()
      |> Enum.filter(&(&1 in ["+", "-", ">", "<", ".", ",", "[", "]"]))
      |> List.to_tuple()

    jumps = build_jump_table(instructions)
    input_bytes = :binary.bin_to_list(input)

    state = %{
      code: instructions,
      size: tuple_size(instructions),
      jumps: jumps,
      pc: 0,
      ptr: 0,
      tape: %{},
      input: input_bytes,
      output: [],
      steps: 0,
      max_steps: max_steps,
      trace: trace?,
      trace_limit: trace_limit
    }

    execute(state)
  end

  defp execute(%{steps: steps, max_steps: max}) when steps > max do
    raise "RuntimeError: Brainfuck execution exceeded #{max} steps (possible infinite loop)"
  end

  defp execute(%{pc: pc, size: size, output: output} = state) when pc >= size do
    if state.trace do
      IO.puts("\n=== HALT (Total steps: #{state.steps}) ===")
      print_tape_snapshot(state, "END")
    end

    output |> Enum.reverse() |> IO.iodata_to_binary()
  end

  defp execute(%{code: code, pc: pc, ptr: ptr, tape: tape, steps: steps} = state) do
    op = elem(code, pc)
    val = Map.get(tape, ptr, 0)

    if state.trace and steps < state.trace_limit do
      print_tape_snapshot(state, op)
    end

    next_state =
      case op do
        "+" ->
          %{state | tape: Map.put(tape, ptr, rem(val + 1, 256)), pc: pc + 1}

        "-" ->
          %{state | tape: Map.put(tape, ptr, rem(val + 255, 256)), pc: pc + 1}

        ">" ->
          %{state | ptr: ptr + 1, pc: pc + 1}

        "<" ->
          %{state | ptr: max(0, ptr - 1), pc: pc + 1}

        "." ->
          %{state | output: [val | state.output], pc: pc + 1}

        "," ->
          {byte, rest} =
            case state.input do
              [h | t] -> {h, t}
              [] -> {0, []}
            end

          %{state | tape: Map.put(tape, ptr, byte), input: rest, pc: pc + 1}

        "[" ->
          next_pc = if val == 0, do: Map.fetch!(state.jumps, pc) + 1, else: pc + 1
          %{state | pc: next_pc}

        "]" ->
          next_pc = if val != 0, do: Map.fetch!(state.jumps, pc) + 1, else: pc + 1
          %{state | pc: next_pc}
      end

    execute(%{next_state | steps: steps + 1})
  end

  defp print_symbol_map(symbols) do
    IO.puts("=== Tape Symbol Map ===")

    symbols
    |> Enum.sort_by(fn {cell, _name} -> cell end)
    |> Enum.each(fn {cell, name} ->
      padded = cell |> Integer.to_string() |> String.pad_leading(3, "0")
      IO.puts("  cell[#{padded}] => #{name}")
    end)

    IO.puts("=======================\n")
  end

  defp print_tape_snapshot(%{steps: steps, pc: pc, ptr: ptr, tape: tape}, op) do
    max_idx = tape |> Map.keys() |> Enum.max(fn -> 0 end) |> max(ptr)
    window_end = max(max_idx, 7)

    cells =
      Enum.map_join(0..window_end, " ", fn idx ->
        v = Map.get(tape, idx, 0) |> Integer.to_string() |> String.pad_leading(3, "0")
        if idx == ptr, do: "[#{v}]", else: " #{v} "
      end)

    IO.puts(
      "step=#{String.pad_leading("#{steps}", 4)} pc=#{String.pad_leading("#{pc}", 4)} op=#{op} | #{cells}"
    )
  end

  defp build_jump_table(instructions) do
    size = tuple_size(instructions)

    {jumps, stack} =
      Enum.reduce(0..(size - 1)//1, {%{}, []}, fn idx, {acc, stack} ->
        case elem(instructions, idx) do
          "[" ->
            {acc, [idx | stack]}

          "]" ->
            case stack do
              [open_idx | rest] -> {acc |> Map.put(open_idx, idx) |> Map.put(idx, open_idx), rest}
              [] -> raise "SyntaxError: Unmatched ']' at instruction #{idx}"
            end

          _ ->
            {acc, stack}
        end
      end)

    if stack != [], do: raise("SyntaxError: Unmatched '[' at instruction #{hd(stack)}")
    jumps
  end
end
