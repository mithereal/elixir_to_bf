defmodule Mix.Tasks.Bf do
  @shortdoc "Compiles an Elixir subset file to Brainfuck"
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, positional, _invalid} =
      OptionParser.parse(args,
        strict: [
          out: :string,
          run: :boolean,
          input: :string,
          pretty: :boolean,
          trace: :boolean,
          trace_limit: :integer,
          sym: :boolean
        ],
        aliases: [o: :out, r: :run, i: :input, p: :pretty, t: :trace, l: :trace_limit]
      )

    case positional do
      [file_path] ->
        unless File.exists?(file_path), do: Mix.raise("File not found: #{file_path}")

        source = File.read!(file_path)

        {bf_code, symbols} =
          ElixirToBF.compile_with_symbols(source, format: Keyword.get(opts, :pretty, true))

        if out_path = opts[:out] do
          File.write!(out_path, bf_code <> "\n")
          raw_len = bf_code |> String.replace("\n", "") |> String.length()

          if Keyword.get(opts, :sym, true) do
            sym_path = out_path <> ".sym"
            write_symbols!(sym_path, symbols)

            Mix.shell().info(
              "Wrote #{raw_len} Brainfuck instructions to #{out_path} (symbols: #{sym_path})"
            )
          else
            Mix.shell().info("Wrote #{raw_len} Brainfuck instructions to #{out_path}")
          end
        else
          unless opts[:trace], do: Mix.shell().info(bf_code)
        end

        if opts[:run] || opts[:trace] do
          input = Keyword.get(opts, :input, "")

          run_opts = [
            trace: Keyword.get(opts, :trace, false),
            trace_limit: Keyword.get(opts, :trace_limit, 200),
            symbols: symbols
          ]

          output = BFInterpreter.run(bf_code, input, run_opts)
          Mix.shell().info("\n--- Output ---")
          Mix.shell().info(output)
        end

      _ ->
        Mix.raise(
          "Usage: mix bf <file.exs> [--out file.bf] [--no-sym] [--run] [--trace] [--trace-limit N] [--input str] [--no-pretty]"
        )
    end
  end

  defp write_symbols!(sym_path, symbols) do
    content =
      symbols
      |> Enum.sort_by(fn {cell, _name} -> cell end)
      |> Enum.map_join("\n", fn {cell, name} -> "#{cell}:#{name}" end)

    File.write!(sym_path, content <> "\n")
  end
end
