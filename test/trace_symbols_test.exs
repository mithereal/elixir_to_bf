defmodule TraceSymbolsTest do
  use ExUnit.Case
  import ExUnit.CaptureIO

  @tag :tmp_dir
  test "mix bf exports .sym sidecar and mix bf.run --trace loads symbol map", %{tmp_dir: tmp_dir} do
    src_path = Path.join(tmp_dir, "calc.exs")
    bf_path = Path.join(tmp_dir, "calc.bf")
    sym_path = bf_path <> ".sym"

    File.write!(src_path, """
    alpha = 10
    beta = 20
    total = alpha + beta
    IO.inspect(total)
    """)

    # 1. Compile with --out and verify .sym file creation
    capture_io(fn ->
      Mix.Tasks.Bf.run([src_path, "--out", bf_path])
    end)

    assert File.exists?(bf_path)
    assert File.exists?(sym_path)

    sym_contents = File.read!(sym_path)
    assert sym_contents =~ "0:alpha"
    assert sym_contents =~ "1:beta"
    assert sym_contents =~ "2:total"

    # 2. Execute raw .bf with --trace and verify symbol map + tape snapshots print
    trace_output =
      capture_io(fn ->
        Mix.Tasks.Bf.Run.run([bf_path, "--trace", "--trace-limit", "5"])
      end)

    assert trace_output =~ "=== Tape Symbol Map ==="
    assert trace_output =~ "cell[000] => alpha"
    assert trace_output =~ "cell[001] => beta"
    assert trace_output =~ "cell[002] => total"
    assert trace_output =~ "step=   0 pc=   0"
    assert trace_output =~ "=== HALT (Total steps:"
    assert trace_output =~ "30"
  end
end
