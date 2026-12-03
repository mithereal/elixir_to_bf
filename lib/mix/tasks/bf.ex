defmodule Mix.Tasks.Bf do
  @shortdoc "Compiles an Elixir subset file to Brainfuck"
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, positional, _invalid} =
      OptionParser.parse(args,
        strict: [out: :string, run: :boolean, input: :string, pretty: :boolean, trace: :boolean, trace_limit: :integer, sym: :boolean, stats: :boolean],
        aliases: [o: :out, r: :run, i: :input, p: :pretty, t: :trace, l: :trace_limit, s: :stats]
      )

    case positional do
      [file_path] ->
        unless File.exists?(file_path), do: Mix.raise("File not found: #{file_path}")

        source = File.read!(file_path)
        {bf_code, symbols, stats} = ElixirToBF.compile_with_stats(source, format: Keyword.get(opts, :pretty, true))

        if out_path = opts[:out] do
          File.write!(out_path, bf_code <> "\n")

          if Keyword.get(opts, :sym, true) do
            sym_path = out_path <> ".sym"
            write_symbols!(sym_path, symbols)
            Mix.shell().info("Wrote #{stats.optimized_instructions} BF instructions to #{out_path} (symbols: #{sym_path})")
          else
            Mix.shell().info("Wrote #{stats.optimized_instructions} BF instructions to #{out_path}")
          end
        else
          unless opts[:run] || opts[:trace] || opts[:stats], do: Mix.shell().info(bf_code)
        end

        if opts[:stats], do: print_stats(stats)

        if opts[:run] || opts[:trace] do
          run_opts = [trace: Keyword.get(opts, :trace, false), trace_limit: Keyword.get(opts, :trace_limit, 200), symbols: symbols]
          output = BFInterpreter.run(bf_code, Keyword.get(opts, :input, ""), run_opts)
          Mix.shell().info("\n--- Output ---")
          Mix.shell().info(output)
        end

      _ ->
        Mix.raise("Usage: mix bf <file.exs> [--out file.bf] [--no-sym] [--run] [--stats] [--trace] [--trace-limit N] [--input str]")
    end
  end

  defp print_stats(stats) do
    Mix.shell().info("""
    === Brainfuck Compilation Stats ===
      Raw Instructions       : #{stats.raw_instructions}
      Optimized Instructions : #{stats.optimized_instructions} (saved #{stats.saved_instructions})
      Tape Cells Allocated   : #{stats.cells_allocated} (#{stats.variables} vars, #{stats.arrays} arrays)
    ===================================
    """)
  end

  defp write_symbols!(sym_path, symbols) do
    content = symbols |> Enum.sort_by(&elem(&1, 0)) |> Enum.map_join("\n", fn {c, n} -> "#{c}:#{n}" end)
    File.write!(sym_path, content <> "\n")
  end
end
