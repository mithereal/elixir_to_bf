defmodule ElixirToBF do
  @moduledoc """
  Feature-complete compiler translating an imperative/functional subset of Elixir
  (including standalone .exs modules, helper functions, range loops, tape arrays,
  and multi-digit decimal I/O) into optimized Brainfuck.
  """

  @builtin_fallbacks [:array]

  defstruct vars: %{}, arrays: %{}, funcs: %{}, next_cell: 0, free_cells: [], ptr: 0, code: []

  def compile(elixir_code, opts \\ []) do
    {bf_code, _symbols} = compile_with_symbols(elixir_code, opts)
    bf_code
  end

  def compile_with_symbols(elixir_code, opts \\ []) do
    ast = Code.string_to_quoted!(elixir_code)
    {func_defs, main_exprs} = partition_defs(ast)

    func_table =
      Map.new(func_defs, fn {:def, _, [{name, _, args}, [do: body]]} ->
        arg_names = Enum.map(args || [], fn {arg, _, _} -> arg end)
        {name, %{params: arg_names, body: body}}
      end)

    state = Enum.reduce(main_exprs, %__MODULE__{funcs: func_table}, &traverse/2)

    raw_bf = state.code |> Enum.reverse() |> IO.iodata_to_binary()
    optimized = optimize(raw_bf)
    bf_code = if Keyword.get(opts, :format, false), do: format_80(optimized), else: optimized

    {bf_code, build_symbol_map(state)}
  end

  @doc "Compiles Elixir code and returns `{bf_code, symbols, stats_map}`."
  def compile_with_stats(elixir_code, opts \\ []) do
    ast = Code.string_to_quoted!(elixir_code)
    {func_defs, main_exprs} = partition_defs(ast)

    func_table =
      Map.new(func_defs, fn {:def, _, [{name, _, args}, [do: body]]} ->
        {name, %{params: Enum.map(args || [], fn {a, _, _} -> a end), body: body}}
      end)

    state = Enum.reduce(main_exprs, %__MODULE__{funcs: func_table}, &traverse/2)
    raw_bf = state.code |> Enum.reverse() |> IO.iodata_to_binary()
    optimized = optimize(raw_bf)
    bf_code = if Keyword.get(opts, :format, false), do: format_80(optimized), else: optimized

    stats = %{
      raw_instructions: String.length(raw_bf),
      optimized_instructions: String.length(optimized),
      saved_instructions: String.length(raw_bf) - String.length(optimized),
      cells_allocated: state.next_cell,
      variables: map_size(state.vars),
      arrays: map_size(state.arrays)
    }

    {bf_code, build_symbol_map(state), stats}
  end


  def format_80(bf_code) do
    bf_code
    |> String.replace(~r/\s+/, "")
    |> String.codepoints()
    |> Enum.chunk_every(80)
    |> Enum.map_join("\n", &Enum.join/1)
  end

  defp optimize(code) do
    reduced =
      code
      |> String.replace("<>", "")
      |> String.replace("><", "")
      |> String.replace("+-", "")
      |> String.replace("-+", "")
      |> String.replace("[-][-]", "[-]")

    if reduced == code, do: code, else: optimize(reduced)
  end

  defp partition_defs({:defmodule, _, [_alias, [do: block]]}), do: partition_defs(block)

  defp partition_defs({:__block__, _, exprs}) do
    {defs, rest} = Enum.split_with(exprs, &match?({:def, _, _}, &1))
    user_defs = Enum.reject(defs, fn {:def, _, [{name, _, _}, _]} -> name in @builtin_fallbacks end)
    {user_defs, rest}
  end

  defp partition_defs(single), do: partition_defs({:__block__, [], [single]})
  defp build_symbol_map(state) do
    var_symbols = Map.new(state.vars, fn {name, cell} -> {cell, Atom.to_string(name)} end)

    array_symbols =
      Enum.reduce(state.arrays, %{}, fn {name, {base, size}}, acc ->
        base_map = %{
          base => "#{name}[idx_scratch]",
          base + 1 => "#{name}[val_scratch]",
          base + 2 => "#{name}[sentinel]"
        }

        elem_map = Map.new(0..(size - 1), fn i -> {base + 3 + i, "#{name}[#{i}]"} end)
        acc |> Map.merge(base_map) |> Map.merge(elem_map)
      end)

    Map.merge(var_symbols, array_symbols)
  end

  # --- Statement Traversal ---

  defp traverse({:import, _, _}, state), do: state
  defp traverse({:__block__, _, exprs}, state), do: Enum.reduce(exprs, state, &traverse/2)
  defp traverse({:defmodule, _, [_alias, [do: block]]}, state), do: traverse(block, state)

  # Module entry-point call at bottom of .exs file: `FizzBuzz.run()`
  defp traverse({{:., _, [{:__aliases__, _, _}, fn_name]}, _, args}, state)
       when is_map_key(state.funcs, fn_name) do
    with_temp(state, fn discard, s -> eval_to_cell(s, {fn_name, [], args}, discard) end)
  end

  # Array declaration: `arr = array(10)`
  defp traverse({:=, _, [{name, _, nil}, {:array, _, [size]}]}, state) when is_integer(size) and size > 0 do
    base = state.next_cell
    total_cells = size + 3
    state = %{state | arrays: Map.put(state.arrays, name, {base, size}), next_cell: base + total_cells}

    Enum.reduce(0..(total_cells - 1), state, fn offset, acc -> clear_cell(acc, base + offset) end)
  end

  # Array element write via bracket syntax: `arr[idx] = val`
  defp traverse({:=, _, [{{:., _, [Access, :get]}, _, [{name, _, nil}, idx_ast]}, val_ast]}, state) do
    {base, _size} = Map.fetch!(state.arrays, name)

    with_temp(state, fn idx_cell, s1 ->
      with_temp(s1, fn val_cell, s2 ->
        s2 |> eval_to_cell(idx_ast, idx_cell) |> eval_to_cell(val_ast, val_cell) |> array_write(base, idx_cell, val_cell)
      end)
    end)
  end

  # Variable assignment (supports `arr = put_elem(arr, i, v)` and `acc = Enum.reduce(...)`)
  defp traverse({:=, _, [{var, _, nil}, expr]}, state) do
    case expr do
      {:put_elem, _, [{arr_name, _, nil}, idx_ast, val_ast]} ->
        arr_info = {base, _size} = Map.fetch!(state.arrays, arr_name)
        state = %{state | arrays: Map.put(state.arrays, var, arr_info)}

        with_temp(state, fn idx_cell, s1 ->
          with_temp(s1, fn val_cell, s2 ->
            s2 |> eval_to_cell(idx_ast, idx_cell) |> eval_to_cell(val_ast, val_cell) |> array_write(base, idx_cell, val_cell)
          end)
        end)

      _ ->
        {dest_cell, state} = get_or_alloc_var(state, var)
        eval_to_cell(state, expr, dest_cell)
    end
  end
  defp traverse({{:., _, [{:__aliases__, _, [:IO]}, :write]}, _, [expr]}, state) do
    with_temp(state, fn tmp, s ->
      s |> eval_to_cell(expr, tmp) |> move_to(tmp) |> emit(".")
    end)
  end

  defp traverse({{:., _, [{:__aliases__, _, [:IO]}, :inspect]}, _, [expr]}, state) do
    with_temp(state, fn val, s1 ->
      with_temp(s1, fn hundreds, s2 ->
        with_temp(s2, fn tens, s3 ->
          with_temp(s3, fn ones, s4 ->
            with_temp(s4, fn rem_h, s5 ->
              with_temp(s5, fn ten_const, s6 ->
                with_temp(s6, fn hundred_const, s7 ->
                  with_temp(s7, fn flag, s8 ->
                    s8
                    |> eval_to_cell(expr, val)
                    |> set_literal(hundred_const, 100)
                    |> set_literal(ten_const, 10)
                    |> div_mod(val, hundred_const, hundreds, rem_h)
                    |> div_mod(rem_h, ten_const, tens, ones)
                    |> set_literal(flag, 0)
                    |> print_digit_if_needed(hundreds, flag, true)
                    |> print_digit_if_needed(tens, flag, true)
                    |> print_digit_always(ones)
                    |> set_literal(flag, 10)
                    |> move_to(flag)
                    |> emit(".")
                  end)
                end)
              end)
            end)
          end)
        end)
      end)
    end)
  end

  defp traverse({{:., _, [{:__aliases__, _, [:IO]}, :puts]}, _, [str]}, state) when is_binary(str) do
    with_temp(state, fn tmp, s ->
      Enum.reduce(String.to_charlist(str <> "\n"), s, fn ascii, acc ->
        acc |> set_literal(tmp, ascii) |> emit(".")
      end)
    end)
  end

  # Range loop: `for i <- start..stop do ... end`
  defp traverse({:for, _, [{:<-, _, [{var, _, nil}, {:.., _, [first_ast, last_ast]}]}, [do: body]]}, state) do
    {i_cell, state} = get_or_alloc_var(state, var)

    with_temp(state, fn stop_cell, s1 ->
      with_temp(s1, fn cond_cell, s2 ->
        s2
        |> eval_to_cell(first_ast, i_cell)
        |> eval_to_cell(last_ast, stop_cell)
        |> eval_to_cell({:<=, [], [{var, [], nil}, last_ast]}, cond_cell)
        |> move_to(cond_cell)
        |> emit("[")
        |> then(&traverse(body, &1))
        |> move_to(i_cell)
        |> emit("+")
        |> eval_to_cell({:<=, [], [{var, [], nil}, last_ast]}, cond_cell)
        |> move_to(cond_cell)
        |> emit("]")
      end)
    end)
  end
  defp traverse({:while, _, [cond_ast, [do: body]]}, state) do
    with_temp(state, fn cond_cell, s ->
      s
      |> eval_to_cell(cond_ast, cond_cell)
      |> move_to(cond_cell)
      |> emit("[")
      |> then(&traverse(body, &1))
      |> eval_to_cell(cond_ast, cond_cell)
      |> move_to(cond_cell)
      |> emit("]")
    end)
  end

  defp traverse({:if, _, [cond_ast, blocks]}, state) do
    then_block = Keyword.fetch!(blocks, :do)
    else_block = Keyword.get(blocks, :else, nil)

    with_temp(state, fn if_flag, s1 ->
      with_temp(s1, fn else_flag, s2 ->
        s3 =
          s2
          |> eval_to_cell(cond_ast, if_flag)
          |> normalize_bool(if_flag)
          |> set_literal(else_flag, 1)
          |> move_to(if_flag)
          |> emit("[")
          |> then(&traverse(then_block, &1))
          |> set_literal(else_flag, 0)
          |> clear_cell(if_flag)
          |> move_to(if_flag)
          |> emit("]")

        if else_block do
          s3
          |> move_to(else_flag)
          |> emit("[")
          |> then(&traverse(else_block, &1))
          |> clear_cell(else_flag)
          |> move_to(else_flag)
          |> emit("]")
        else
          s3
        end
      end)
    end)
  end

  # --- Recursive Expression Evaluator ---

  defp eval_to_cell(state, val, dest) when is_integer(val), do: set_literal(state, dest, val)

  defp eval_to_cell(state, {var, _, nil}, dest) do
    src = fetch_var!(state, var)
    copy_cell(state, src, dest)
  end

  # Single-byte input: `ch = IO.read()`
  defp eval_to_cell(state, {{:., _, [{:__aliases__, _, [:IO]}, :read]}, _, _}, dest) do
    state |> move_to(dest) |> emit(",")
  end

  # Multi-digit decimal input: `num = IO.gets()` (parses ASCII digits until '\n' or EOF)
  defp eval_to_cell(state, {{:., _, [{:__aliases__, _, [:IO]}, :gets]}, _, _}, dest) do
    with_temp(state, fn ch, s1 ->
      with_temp(s1, fn is_digit, s2 ->
        with_temp(s2, fn ten, s3 ->
          with_temp(s3, fn tmp_prod, s4 ->
            s4
            |> clear_cell(dest)
            |> set_literal(ten, 10)
            |> move_to(ch)
            |> emit(",")
            |> eval_digit_check(ch, is_digit)
            |> move_to(is_digit)
            |> emit("[")
              # dest = dest * 10 + (ch - 48)
            |> mul_cells(dest, ten, tmp_prod)
            |> move_cell(tmp_prod, dest)
            |> move_to(ch)
            |> emit(String.duplicate("-", 48))
            |> emit("[-")
            |> move_to(dest)
            |> emit("+")
            |> move_to(ch)
            |> emit("]")
            |> move_to(ch)
            |> emit(",")
            |> eval_digit_check(ch, is_digit)
            |> move_to(is_digit)
            |> emit("]")
          end)
        end)
      end)
    end)
  end
  # Tuple/Array read via `elem(arr, idx)`
  defp eval_to_cell(state, {:elem, _, [{name, _, nil}, idx_ast]}, dest) do
    {base, _size} = Map.fetch!(state.arrays, name)

    with_temp(state, fn idx_cell, s ->
      s |> eval_to_cell(idx_ast, idx_cell) |> array_read(base, idx_cell, dest)
    end)
  end

  # Array read via bracket syntax `arr[idx]`
  defp eval_to_cell(state, {{:., _, [Access, :get]}, _, [{name, _, nil}, idx_ast]}, dest) do
    {base, _size} = Map.fetch!(state.arrays, name)

    with_temp(state, fn idx_cell, s ->
      s |> eval_to_cell(idx_ast, idx_cell) |> array_read(base, idx_cell, dest)
    end)
  end

  # Inlined helper function call: `foo(arg1, arg2)`
  defp eval_to_cell(state, {fn_name, _, args}, dest) when is_map_key(state.funcs, fn_name) do
    %{params: params, body: body} = Map.fetch!(state.funcs, fn_name)
    {arg_cells, state} = Enum.map_reduce(args, state, fn arg, st ->
      {c, st} = alloc_cell(st)
      {c, eval_to_cell(st, arg, c)}
    end)

    saved_vars = state.vars
    fn_vars = Enum.zip(params, arg_cells) |> Map.new() |> then(&Map.merge(saved_vars, &1))

    state = eval_block_to_cell(%{state | vars: fn_vars}, body, dest)
    state = Enum.reduce(arg_cells, state, fn c, st -> free_cell(st, c) end)
    %{state | vars: saved_vars}
  end

  # `Enum.reduce(first..last, init_expr, fn i, acc -> body end)`
  defp eval_to_cell(state, {{:., _, [{:__aliases__, _, [:Enum]}, :reduce]}, _, [{:.., _, [first_ast, last_ast]}, init_ast, {:fn, _, [{:->, _, [[{item_var, _, nil}, {acc_var, _, nil}], body]}]}]}, dest) do
    {i_cell, state} = get_or_alloc_var(state, item_var)
    {acc_cell, state} = get_or_alloc_var(state, acc_var)

    with_temp(state, fn cond_cell, s ->
      s
      |> eval_to_cell(init_ast, acc_cell)
      |> eval_to_cell(first_ast, i_cell)
      |> eval_to_cell({:<=, [], [{item_var, [], nil}, last_ast]}, cond_cell)
      |> move_to(cond_cell)
      |> emit("[")
      |> eval_block_to_cell(body, acc_cell)
      |> move_to(i_cell)
      |> emit("+")
      |> eval_to_cell({:<=, [], [{item_var, [], nil}, last_ast]}, cond_cell)
      |> move_to(cond_cell)
      |> emit("]")
      |> copy_cell(acc_cell, dest)
    end)
  end

  defp eval_to_cell(state, {op, _, [expr]}, dest) when op in [:not, :!] do
    with_temp(state, fn tmp, s ->
      s |> eval_to_cell(expr, tmp) |> set_literal(dest, 1) |> move_to(tmp) |> emit("[") |> set_literal(dest, 0) |> clear_cell(tmp) |> move_to(tmp) |> emit("]")
    end)
  end
  defp eval_to_cell(state, {op, _, [lhs, rhs]}, dest) when op in [:+, :-] do
    char = if op == :+, do: "+", else: "-"

    with_temp(state, fn a, s1 ->
      with_temp(s1, fn b, s2 ->
        s2 |> eval_to_cell(lhs, a) |> eval_to_cell(rhs, b) |> move_cell(a, dest) |> move_to(b) |> emit("[-") |> move_to(dest) |> emit(char) |> move_to(b) |> emit("]")
      end)
    end)
  end

  defp eval_to_cell(state, {:*, _, [lhs, rhs]}, dest) do
    with_temp(state, fn a, s1 ->
      with_temp(s1, fn b, s2 ->
        s2 |> eval_to_cell(lhs, a) |> eval_to_cell(rhs, b) |> mul_cells(a, b, dest)
      end)
    end)
  end

  defp eval_to_cell(state, {op, _, [lhs, rhs]}, dest) when op in [:div, :rem] do
    with_temp(state, fn dividend, s1 ->
      with_temp(s1, fn divisor, s2 ->
        with_temp(s2, fn quot, s3 ->
          with_temp(s3, fn rem_cell, s4 ->
            s5 = s4 |> eval_to_cell(lhs, dividend) |> eval_to_cell(rhs, divisor) |> div_mod(dividend, divisor, quot, rem_cell)
            if op == :div, do: move_cell(s5, quot, dest), else: move_cell(s5, rem_cell, dest)
          end)
        end)
      end)
    end)
  end

  defp eval_to_cell(state, {:==, _, [lhs, rhs]}, dest) do
    with_temp(state, fn a, s1 ->
      with_temp(s1, fn b, s2 ->
        s2 |> eval_to_cell(lhs, a) |> eval_to_cell(rhs, b) |> move_to(b) |> emit("[-") |> move_to(a) |> emit("-") |> move_to(b) |> emit("]") |> set_literal(dest, 1) |> move_to(a) |> emit("[") |> set_literal(dest, 0) |> clear_cell(a) |> move_to(a) |> emit("]")
      end)
    end)
  end

  defp eval_to_cell(state, {:!=, _, [lhs, rhs]}, dest) do
    with_temp(state, fn eq, s ->
      s |> eval_to_cell({:==, [], [lhs, rhs]}, eq) |> set_literal(dest, 1) |> move_to(eq) |> emit("[") |> set_literal(dest, 0) |> clear_cell(eq) |> move_to(eq) |> emit("]")
    end)
  end

  defp eval_to_cell(state, {:>, _, [lhs, rhs]}, dest) do
    with_temp(state, fn a, s1 ->
      with_temp(s1, fn b, s2 ->
        s2 |> eval_to_cell(lhs, a) |> eval_to_cell(rhs, b) |> gt_cells(a, b, dest)
      end)
    end)
  end

  defp eval_to_cell(state, {:<, _, [lhs, rhs]}, dest), do: eval_to_cell(state, {:>, [], [rhs, lhs]}, dest)
  defp eval_to_cell(state, {:>=, _, [lhs, rhs]}, dest), do: eval_to_cell(state, {:not, [], [{:<, [], [lhs, rhs]}]}, dest)
  defp eval_to_cell(state, {:<=, _, [lhs, rhs]}, dest), do: eval_to_cell(state, {:not, [], [{:>, [], [lhs, rhs]}]}, dest)

  defp eval_to_cell(state, {:and, _, [lhs, rhs]}, dest) do
    with_temp(state, fn a, s1 ->
      with_temp(s1, fn b, s2 ->
        s2 |> eval_to_cell(lhs, a) |> eval_to_cell(rhs, b) |> clear_cell(dest) |> move_to(a) |> emit("[") |> move_to(b) |> emit("[") |> set_literal(dest, 1) |> clear_cell(b) |> move_to(b) |> emit("]") |> clear_cell(a) |> move_to(a) |> emit("]")
      end)
    end)
  end

  defp eval_to_cell(state, {:or, _, [lhs, rhs]}, dest) do
    with_temp(state, fn a, s1 ->
      with_temp(s1, fn b, s2 ->
        s2 |> eval_to_cell(lhs, a) |> eval_to_cell(rhs, b) |> clear_cell(dest) |> move_to(a) |> emit("[") |> set_literal(dest, 1) |> clear_cell(a) |> move_to(a) |> emit("]") |> move_to(b) |> emit("[") |> set_literal(dest, 1) |> clear_cell(b) |> move_to(b) |> emit("]")
      end)
    end)
  end
  # --- Core Tape Algorithms & Helpers ---

  defp eval_block_to_cell(state, {:__block__, _, exprs}, dest) do
    {init, [last]} = Enum.split(exprs, -1)
    state |> then(&Enum.reduce(init, &1, fn e, acc -> traverse(e, acc) end)) |> eval_to_cell(last, dest)
  end

  defp eval_block_to_cell(state, single, dest), do: eval_to_cell(state, single, dest)

  # Sets dest = 1 if ch in 48..57 ('0'..'9'), else 0
  defp eval_digit_check(state, ch_cell, dest) do
    with_temp(state, fn min_c, s1 ->
      with_temp(s1, fn max_c, s2 ->
        with_temp(s2, fn ge_min, s3 ->
          with_temp(s3, fn le_max, s4 ->
            s4
            |> set_literal(min_c, 47)
            |> set_literal(max_c, 58)
            |> gt_cells(ch_cell, min_c, ge_min)
            |> gt_cells(max_c, ch_cell, le_max)
            |> clear_cell(dest)
            |> move_to(ge_min)
            |> emit("[")
            |> move_to(le_max)
            |> emit("[")
            |> set_literal(dest, 1)
            |> clear_cell(le_max)
            |> move_to(le_max)
            |> emit("]")
            |> clear_cell(ge_min)
            |> move_to(ge_min)
            |> emit("]")
          end)
        end)
      end)
    end)
  end

  defp mul_cells(state, a_src, b_src, dest) do
    with_temp(state, fn a, s1 ->
      with_temp(s1, fn b, s2 ->
        with_temp(s2, fn tmp, s3 ->
          s3
          |> copy_cell(a_src, a)
          |> copy_cell(b_src, b)
          |> clear_cell(dest)
          |> move_to(a)
          |> emit("[-")
          |> move_to(b)
          |> emit("[-")
          |> move_to(dest)
          |> emit("+")
          |> move_to(tmp)
          |> emit("+")
          |> move_to(b)
          |> emit("]")
          |> move_cell(tmp, b)
          |> move_to(a)
          |> emit("]")
        end)
      end)
    end)
  end

  # --- Core Tape Algorithms ---

  defp gt_cells(state, a_src, b_src, dest) do
    with_temp(state, fn a, s1 ->
      with_temp(s1, fn b, s2 ->
        with_temp(s2, fn a_nz, s3 ->
          with_temp(s3, fn b_nz, s4 ->
            with_temp(s4, fn loop, s5 ->
              with_temp(s5, fn tmp, s6 ->
                s6
                |> copy_cell(a_src, a)
                |> copy_cell(b_src, b)
                |> clear_cell(dest)
                |> set_literal(loop, 1)
                |> move_to(loop)
                |> emit("[")
                |> copy_cell(a, tmp)
                |> clear_cell(a_nz)
                |> move_to(tmp)
                |> emit("[")
                |> set_literal(a_nz, 1)
                |> clear_cell(tmp)
                |> move_to(tmp)
                |> emit("]")
                |> copy_cell(b, tmp)
                |> clear_cell(b_nz)
                |> move_to(tmp)
                |> emit("[")
                |> set_literal(b_nz, 1)
                |> clear_cell(tmp)
                |> move_to(tmp)
                |> emit("]")
                |> clear_cell(loop)
                |> move_to(a_nz)
                |> emit("[")
                |> set_literal(tmp, 1)
                |> move_to(b_nz)
                |> emit("[")
                |> move_to(a)
                |> emit("-")
                |> move_to(b)
                |> emit("-")
                |> set_literal(loop, 1)
                |> set_literal(tmp, 0)
                |> clear_cell(b_nz)
                |> move_to(b_nz)
                |> emit("]")
                |> move_to(tmp)
                |> emit("[")
                |> set_literal(dest, 1)
                |> clear_cell(tmp)
                |> move_to(tmp)
                |> emit("]")
                |> clear_cell(a_nz)
                |> move_to(a_nz)
                |> emit("]")
                |> move_to(loop)
                |> emit("]")
              end)
            end)
          end)
        end)
      end)
    end)
  end

  defp div_mod(state, dividend_src, divisor_src, quot, rem_cell) do
    with_temp(state, fn n, s1 ->
      with_temp(s1, fn d, s2 ->
        with_temp(s2, fn cmp, s3 ->
          s3
          |> copy_cell(dividend_src, n)
          |> copy_cell(divisor_src, d)
          |> clear_cell(quot)
          |> gt_cells(d, n, cmp)
          |> invert_bool(cmp)
          |> move_to(cmp)
          |> emit("[")
          |> sub_cell(n, d)
          |> move_to(quot)
          |> emit("+")
          |> gt_cells(d, n, cmp)
          |> invert_bool(cmp)
          |> move_to(cmp)
          |> emit("]")
          |> move_cell(n, rem_cell)
        end)
      end)
    end)
  end

  defp array_write(state, base, idx_cell, val_cell) do
    state
    |> copy_cell(idx_cell, base)
    |> copy_cell(val_cell, base + 1)
    |> clear_cell(base + 2)
    |> move_to(base)
    |> emit("[->[->+<]>[-<+>]<<]")
    |> emit(">>>[-]<<[->>+<<]<")
    |> emit(">>[<<]")
    |> Map.put(:ptr, base + 2)
  end

  defp array_read(state, base, idx_cell, dest_cell) do
    state
    |> copy_cell(idx_cell, base)
    |> clear_cell(base + 1)
    |> clear_cell(base + 2)
    |> move_to(base)
    |> emit("[->[->+<]>[-<+>]<<]")
    |> emit(">>>[-<+<+>>]<[-<+>]<<")
    |> emit(">>[[-<<+>>]<<]")
    |> Map.put(:ptr, base + 2)
    |> move_cell(base + 1, dest_cell)
  end

  defp print_digit_if_needed(state, digit_cell, flag_cell, update_flag?) do
    with_temp(state, fn cond_c, s1 ->
      with_temp(s1, fn ascii_c, s2 ->
        s3 =
          s2
          |> copy_cell(digit_cell, cond_c)
          |> move_to(flag_cell)
          |> emit("[")
          |> set_literal(cond_c, 1)
          |> clear_cell(flag_cell)
          |> move_to(flag_cell)
          |> emit("]")
          |> move_to(cond_c)
          |> emit("[")
          |> copy_cell(digit_cell, ascii_c)
          |> move_to(ascii_c)
          |> emit(String.duplicate("+", 48) <> ".")
          |> clear_cell(cond_c)

        s4 = if update_flag?, do: set_literal(s3, flag_cell, 1), else: s3
        s4 |> move_to(cond_c) |> emit("]")
      end)
    end)
  end

  defp print_digit_always(state, digit_cell) do
    with_temp(state, fn ascii_c, s ->
      s
      |> copy_cell(digit_cell, ascii_c)
      |> move_to(ascii_c)
      |> emit(String.duplicate("+", 48) <> ".")
    end)
  end

  defp get_or_alloc_var(state, var) do
    case Map.fetch(state.vars, var) do
      {:ok, cell} ->
        {cell, state}

      :error ->
        {cell, state} = alloc_cell(state)
        {cell, %{state | vars: Map.put(state.vars, var, cell)}}
    end
  end

  defp fetch_var!(state, var), do: Map.fetch!(state.vars, var)

  defp alloc_cell(%{free_cells: [cell | rest]} = state), do: {cell, %{state | free_cells: rest}}
  defp alloc_cell(%{next_cell: cell} = state), do: {cell, %{state | next_cell: cell + 1}}
  defp free_cell(state, cell), do: %{state | free_cells: [cell | state.free_cells]}

  defp with_temp(state, fun) do
    {cell, state} = alloc_cell(state)
    state = fun.(cell, state)
    free_cell(state, cell)
  end

  defp clear_cell(state, cell), do: state |> move_to(cell) |> emit("[-]")

  defp set_literal(state, cell, val) when val >= 0,
    do: state |> clear_cell(cell) |> emit(String.duplicate("+", rem(val, 256)))

  defp normalize_bool(state, cell) do
    with_temp(state, fn tmp, s ->
      s
      |> clear_cell(tmp)
      |> move_to(cell)
      |> emit("[")
      |> set_literal(tmp, 1)
      |> clear_cell(cell)
      |> move_to(cell)
      |> emit("]")
      |> move_cell(tmp, cell)
    end)
  end

  defp invert_bool(state, cell) do
    with_temp(state, fn tmp, s ->
      s
      |> set_literal(tmp, 1)
      |> move_to(cell)
      |> emit("[")
      |> set_literal(tmp, 0)
      |> clear_cell(cell)
      |> move_to(cell)
      |> emit("]")
      |> move_cell(tmp, cell)
    end)
  end

  defp sub_cell(state, target, amount_cell) do
    with_temp(state, fn tmp, s ->
      s
      |> clear_cell(tmp)
      |> move_to(amount_cell)
      |> emit("[-")
      |> move_to(target)
      |> emit("-")
      |> move_to(tmp)
      |> emit("+")
      |> move_to(amount_cell)
      |> emit("]")
      |> move_cell(tmp, amount_cell)
    end)
  end

  defp move_cell(state, src, dest) when src == dest, do: state

  defp move_cell(state, src, dest) do
    state
    |> clear_cell(dest)
    |> move_to(src)
    |> emit("[-")
    |> move_to(dest)
    |> emit("+")
    |> move_to(src)
    |> emit("]")
  end

  defp copy_cell(state, src, dest) when src == dest, do: state

  defp copy_cell(state, src, dest) do
    with_temp(state, fn tmp, s ->
      s
      |> clear_cell(dest)
      |> clear_cell(tmp)
      |> move_to(src)
      |> emit("[-")
      |> move_to(dest)
      |> emit("+")
      |> move_to(tmp)
      |> emit("+")
      |> move_to(src)
      |> emit("]")
      |> move_cell(tmp, src)
    end)
  end

  defp move_to(state, target) do
    diff = target - state.ptr

    moves =
      cond do
        diff > 0 -> String.duplicate(">", diff)
        diff < 0 -> String.duplicate("<", abs(diff))
        true -> ""
      end

    %{state | ptr: target} |> emit(moves)
  end

  defp emit(state, ""), do: state
  defp emit(state, str), do: %{state | code: [str | state.code]}
end
