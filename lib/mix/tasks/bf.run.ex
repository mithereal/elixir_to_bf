defmodule Mix.Tasks.Bf.Run do
  @shortdoc "Executes a raw Brainfuck (.bf) file directly with optional tape debugging"
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, positional, _invalid} =
      OptionParser.parse(args,
        strict: [input: :string, trace: :boolean, trace_limit: :integer, symbols: :string],
        aliases: [i: :input, t: :trace, l: :trace_limit, s: :symbols]
      )

    case positional do
      [bf_path] ->
        unless File.exists?(bf_path), do: Mix.raise("Brainfuck file not found: #{bf_path}")

        bf_code = File.read!(bf_path)
        input = Keyword.get(opts, :input, "")
        sym_path = Keyword.get(opts, :symbols, bf_path <> ".sym")
        symbols = load_symbols(sym_path)

        run_opts = [
          trace: Keyword.get(opts, :trace, false),
          trace_limit: Keyword.get(opts, :trace_limit, 200),
          symbols: symbols
        ]

        output = BFInterpreter.run(bf_code, input, run_opts)
        if run_opts[:trace], do: Mix.shell().info("\n--- Program Output ---")
        Mix.shell().info(output)

      _ ->
        Mix.raise(
          "Usage: mix bf.run <program.bf> [--input str] [--trace] [--trace-limit N] [--symbols path]"
        )
    end
  end

  defp load_symbols(sym_path) do
    if File.exists?(sym_path) do
      sym_path
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.reduce(%{}, fn line, acc ->
        case String.split(line, ":", parts: 2) do
          [cell_str, name] -> Map.put(acc, String.to_integer(cell_str), name)
          _ -> acc
        end
      end)
    else
      %{}
    end
  end
end
