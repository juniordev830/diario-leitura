# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "stringio"
require "json"
require "csv"
require "open3"
require "rbconfig"
require_relative "../lib/reading_diary/cli"

class ReadingDiaryCLITest < Minitest::Test
  def setup
    @directory = Dir.mktmpdir("reading-cli-")
    @path = File.join(@directory, "books.json")
  end

  def teardown
    FileUtils.remove_entry(@directory) if File.exist?(@directory)
  end

  def call(command, *args)
    out = StringIO.new
    err = StringIO.new
    code = ReadingDiary::CLI.run([command, @path, *args], out: out, err: err)
    [code, out.string.empty? ? nil : JSON.parse(out.string), err.string]
  end

  def seed
    code, book, = call("add", "book", "Livro", "100")
    assert_equal 0, code
    assert_equal "book", book["id"]
  end

  def test_notes_filters_inclusive_dates_with_original_session_index
    seed
    assert_equal 0, call("read", "book", "2026-11-07", "10", "Tema antigo")[0]
    assert_equal 0, call("read", "book", "2026-11-08", "20", "Tema no limite")[0]
    assert_equal 0, call("read", "book", "2026-11-09", "30", "Outro assunto")[0]
    original = File.binread(@path)
    cli = File.expand_path("../bin/diario.rb", __dir__)
    out, err, status = Open3.capture3(RbConfig.ruby, cli, "notes", @path, "tema", "book",
                                      "--from", "2026-11-08", "--to", "2026-11-08")
    assert status.success?, err
    assert_equal [["2026-11-08", 1]], JSON.parse(out).map { |item| item.values_at("date", "session_index") }
    assert_equal [0, 1], call("notes", "tema")[1].map { |item| item["session_index"] }
    assert_equal [1], call("notes", "tema", "--from", "2026-11-08")[1].map { |item| item["session_index"] }
    for args in [["--to"], ["--to", "2026-02-30"],
                 ["--from", "2026-11-09", "--to", "2026-11-08"],
                 ["--from", "2026-11-08", "--from", "2026-11-07"]]
      assert_equal 2, call("notes", "tema", *args)[0]
    end
    assert_equal original, File.binread(@path)
  end

  def test_help_displays_available_commands
    out = StringIO.new
    assert_equal 0, ReadingDiary::CLI.run(["help"], out: out)
    assert_includes out.string, "export"
    assert_includes out.string, "backup"
  end

  def test_add_creates_json_and_summary
    seed
    assert File.file?(@path)
    code, summary, = call("summary")
    assert_equal 0, code
    assert_equal 0, summary[0]["current_page"]
    assert_equal 100, summary[0]["pages"]
  end

  def test_read_updates_summary
    seed
    code, session, = call("read", "book", "2026-11-08", "25", "Capitulo 1")
    assert_equal 0, code
    assert_equal 25, session["page"]
    assert_equal 25.0, call("summary")[1][0]["percent"]
  end

  def test_list_and_search
    seed
    assert_equal "book", call("list")[1][0]["id"]
    assert_equal "book", call("search", "livro")[1][0]["id"]
    assert_empty call("search", "inexistente")[1]
  end

  def test_terminal_search_combines_title_tag_and_status_without_rewriting_diary
    call("add", "campo", "Livro de campo", "100")
    call("add", "viagem", "Livro de viagem", "100")
    call("add", "pratica", "Livro de prática", "100")
    call("add", "guia", "Guia sintético", "100")
    %w[campo viagem guia].each { |id| call("tag", id, "estudo") }
    call("read", "campo", "2026-11-08", "20", "A")
    call("read", "pratica", "2026-11-08", "20", "B")
    call("read", "guia", "2026-11-08", "20", "C")
    before = File.binread(@path)
    entry = File.expand_path("../bin/diario.rb", __dir__)

    stdout, stderr, status = Open3.capture3(RbConfig.ruby, entry, "search", @path,
                                         "livro", "--status", "reading", "--tag", "estudo")
    assert status.success?, stderr
    assert_empty stderr
    assert_equal [{ "id" => "campo", "title" => "Livro de campo", "tags" => ["estudo"] }], JSON.parse(stdout)
    assert_equal %w[campo viagem pratica], call("search", "livro")[1].map { |book| book["id"] }
    assert_equal ["viagem"], call("search", "", "--tag", "estudo", "--status", "unread")[1].map { |book| book["id"] }
    assert_equal before, File.binread(@path)
  end

  def test_search_rejects_incomplete_duplicate_and_invalid_filters
    seed
    before = File.binread(@path)
    [["--status"], ["--tag", "--status", "reading"], ["--tag", "a", "--tag", "b"],
     ["--unknown", "x"], ["--status", "inexistente"], ["--tag", "inválida"]].each do |flags|
      code, output, error = call("search", "livro", *flags)
      assert_equal 2, code, flags.inspect
      assert_nil output
      assert_match(/Erro:/, error)
    end
    assert_equal before, File.binread(@path)
  end

  def test_streak_range_counts_only_active_days_in_the_inclusive_period
    seed
    call("read", "book", "2026-11-01", "10", "Nota sintética")
    call("read", "book", "2026-11-02", "20", "")
    call("read", "book", "2026-11-04", "35", "")
    call("read", "book", "2026-11-05", "35", "")
    before = File.binread(@path)
    assert_equal [0, { "longest" => 2, "last" => 1, "ended_on" => "2026-11-04" }, ""], call("streak")
    assert_equal [0, { "longest" => 1, "last" => 1, "ended_on" => "2026-11-04" }, ""],
                 call("streak", "2026-11-02", "2026-11-04")
    assert_equal [0, { "longest" => 0, "last" => 0, "ended_on" => nil }, ""],
                 call("streak", "2026-11-05", "2026-11-05")
    [["2026-11-02"], ["2026-11-05", "2026-11-02"], ["2026-02-30", "2026-11-05"]].each do |dates|
      code, result, error = call("streak", *dates)
      assert_equal 2, code
      assert_nil result
      assert_match(/Erro:/, error)
    end
    assert_equal before, File.binread(@path)
  end

  def test_weekly_reference_range_is_read_only_and_rejects_incomplete_dates
    assert_equal [0, {}, ""], call("weekly")
    refute File.exist?(@path)
    seed
    call("read", "book", "2026-11-01", "20", "Nota fictícia")
    call("read", "book", "2026-11-02", "45", "Capítulo")
    original = File.binread(@path)
    assert_equal [0, { "2026-10-26" => 20, "2026-11-02" => 25 }, ""], call("weekly")
    assert_equal [0, { "2026-11-02" => 25 }, ""], call("weekly", "2026-11-02", "2026-11-02")
    assert_equal 2, call("weekly", "2026-11-02")[0]
    assert_equal 2, call("weekly", "2026-02-30", "2026-11-02")[0]
    assert_equal 2, call("weekly", "2026-11-02", "2026-10-30")[0]
    assert_equal original, File.binread(@path)
  end

  def test_weekly_filters_one_book_and_preserves_prior_page_delta
    seed
    assert_equal 0, call("add", "extra", "Livro extra", "100")[0]
    assert_equal 0, call("read", "book", "2026-11-01", "20", "Antes")[0]
    assert_equal 0, call("read", "book", "2026-11-02", "45", "Dentro")[0]
    assert_equal 0, call("read", "extra", "2026-11-02", "60", "Outro livro")[0]
    original = File.binread(@path)
    assert_equal [0, { "2026-11-02" => 25 }, ""], call("weekly", "--book", "book", "--from", "2026-11-02")
    assert_equal [0, { "2026-10-26" => 20 }, ""], call("weekly", "--to", "2026-11-01")
    assert_equal 2, call("weekly", "--book", "book", "--book", "extra")[0]
    assert_equal 2, call("weekly", "2026-11-02", "--to", "2026-11-03")[0]
    assert_equal original, File.binread(@path)
  end

  def test_monthly_accepts_inclusive_dates_and_counts_page_deltas_across_a_year
    seed
    call("read", "book", "2025-12-29", "10", "Antes")
    call("read", "book", "2025-12-31", "25", "Fim do ano")
    call("read", "book", "2026-01-01", "40", "Início do ano")
    call("read", "book", "2026-01-02", "60", "Depois")
    original = File.binread(@path)
    entry = File.expand_path("../bin/diario.rb", __dir__)

    output, error, status = Open3.capture3(RbConfig.ruby, entry, "monthly", @path, "2025-12-31", "2026-01-01")
    assert status.success?, error
    assert_empty error
    assert_equal({ "2025-12" => 15, "2026-01" => 15 }, JSON.parse(output))
    assert_equal [0, { "2025-12" => 25, "2026-01" => 35 }, ""], call("monthly")
    assert_equal [0, {}, ""], call("monthly", "2025-12-01", "2025-12-02")
    [%w[2026-01-01], %w[2026-02-30 2026-03-01], %w[2026-01-02 2026-01-01]].each do |range|
      code, report, failure = call("monthly", *range)
      assert_equal 2, code
      assert_nil report
      assert_match(/Erro:/, failure)
    end
    assert_equal original, File.binread(@path)
  end

  def test_monthly_filters_one_book_and_accepts_an_open_date_range
    seed
    assert_equal 0, call("add", "other", "Outro", "120")[0]
    assert_equal 0, call("read", "book", "2025-12-31", "20", "")[0]
    assert_equal 0, call("read", "book", "2026-01-01", "35", "")[0]
    assert_equal 0, call("read", "other", "2026-01-01", "90", "")[0]
    original = File.binread(@path)
    entry = File.expand_path("../bin/diario.rb", __dir__)
    output, error, status = Open3.capture3(
      RbConfig.ruby, entry, "monthly", @path, "--book", "book", "--from", "2026-01-01"
    )
    assert status.success?, error
    assert_empty error
    assert_equal({ "2026-01" => 15 }, JSON.parse(output))
    assert_equal [0, { "2026-01" => 105 }, ""], call("monthly", "--from", "2026-01-01")
    assert_equal [0, { "2025-12" => 20 }, ""], call("monthly", "--to", "2025-12-31", "--book", "book")
    [%w[--book missing], %w[--book book --book other], %w[--book], %w[2026-01-01 --book book]].each do |flags|
      code, report, failure = call("monthly", *flags)
      assert_equal 2, code
      assert_nil report
      assert_match(/Erro:/, failure)
    end
    assert_equal original, File.binread(@path)
  end

  def test_rename_changes_title
    seed
    code, book, = call("rename", "book", "Novo")
    assert_equal 0, code
    assert_equal "Novo", book["title"]
    assert_equal "Novo", call("summary")[1][0]["title"]
  end

  def test_tag_rejects_empty_entries_without_clearing_existing_tags
    assert_equal 0, call("add", "book", "Livro", "100")[0]
    assert_equal [0, ["estudo"], ""], call("tag", "book", "estudo")
    original = File.binread(@path)
    entry = File.expand_path("../bin/diario.rb", __dir__)

    [",", "ruby,", ",ruby", "ruby,,leitura"].each do |tags|
      output, error, status = Open3.capture3(RbConfig.ruby, entry, "tag", @path, "book", tags)
      assert_equal 2, status.exitstatus
      assert_empty output
      assert_includes error, "etiquetas invalidas"
      assert_equal original, File.binread(@path)
    end

    assert_equal [0, [], ""], call("tag", "book", "")
    assert_equal [], call("book", "book")[1]["tags"]
  end

  def test_tag_and_goal_are_persistent
    seed
    assert_equal %w[ruby leitura], call("tag", "book", "ruby,leitura")[1]
    assert_equal 12, call("goal", "book", "12")[1]["goal"]
    assert_equal %w[ruby leitura], call("book", "book")[1]["tags"]
    assert_equal 12, call("book", "book")[1]["goal_pages_per_day"]
  end

  def test_goal_off_removes_goal
    seed
    call("goal", "book", "12")
    code, book, = call("goal", "book", "off")
    assert_equal 0, code
    refute book.key?("goal")
  end

  def test_undo_restores_previous_page
    seed
    call("read", "book", "2026-11-01", "20", "A")
    call("read", "book", "2026-11-02", "45", "B")
    code, removed, = call("undo", "book")
    assert_equal 0, code
    assert_equal 45, removed["page"]
    assert_equal 20, call("summary")[1][0]["current_page"]
  end

  def test_remove_requires_confirmation
    seed
    code, _, error = call("remove", "book", "no")
    assert_equal 2, code
    assert_match(/CONFIRM/, error)
    assert_equal 1, call("list")[1].size
    assert_equal 0, call("remove", "book", "CONFIRM")[0]
    assert_empty call("list")[1]
  end

  def test_stats_aggregates_reading
    seed
    call("read", "book", "2026-11-08", "25", "A")
    code, report, = call("stats")
    assert_equal 0, code
    assert_equal 25, report["pages_read"]
    assert_equal 1, report["reading"]
    assert_equal 1, report["active_days"]
  end

  def test_book_report_includes_status_and_remaining
    seed
    call("read", "book", "2026-11-08", "100", "Fim")
    report = call("book", "book")[1]
    assert_equal "finished", report["status"]
    assert_equal 0, report["remaining_pages"]
  end

  def test_book_report_as_of_counts_only_sessions_through_the_date
    seed
    call("read", "book", "2026-11-07", "10", "Antes")
    call("read", "book", "2026-11-08", "20", "No dia")
    call("read", "book", "2026-11-08", "30", "Mesmo dia")
    call("read", "book", "2026-11-09", "30", "Sem avanço")
    call("read", "book", "2026-11-10", "100", "Fim")
    call("tag", "book", "ruby")
    call("goal", "book", "20")
    call("rename", "book", "Título atual")
    bytes_before = File.binread(@path)
    current = call("book", "book")[1]

    code, report, error = call("book", "book", "--as-of", "2026-11-09")
    assert_equal 0, code, error
    assert_equal current.merge(
      "read_pages" => 30, "remaining_pages" => 70, "completion_percent" => 30.0,
      "sessions" => 4, "active_days" => 2, "average_pages_per_active_day" => 15.0,
      "last_read" => "2026-11-09", "status" => "reading"
    ), report
    assert_equal ["Título atual", ["ruby"], 20], report.values_at("title", "tags", "goal_pages_per_day")

    code, before, error = call("book", "book", "--as-of", "2026-11-06")
    assert_equal 0, code, error
    assert_equal [0, 0, 0, nil, "unread"], before.values_at("read_pages", "sessions", "active_days", "last_read", "status")
    assert_equal current, call("book", "book", "--as-of", "2026-11-10")[1]
    assert_equal current, call("book", "book")[1]
    assert_equal bytes_before, File.binread(@path)
  end

  def test_book_report_as_of_rejects_invalid_arguments
    seed
    [
      ["--as-of"], ["--date", "2026-11-08"], ["--as-of", "2026-02-30"],
      ["--as-of", "2026-11-08", "--as-of", "2026-11-08"]
    ].each do |args|
      code, result, error = call("book", "book", *args)
      assert_equal 2, code
      assert_nil result
      assert_match(/Erro:/, error)
    end
  end

  def test_history_contains_deltas
    seed
    call("read", "book", "2026-11-07", "10", "A")
    call("read", "book", "2026-11-08", "35", "B")
    assert_equal [10, 25], call("history", "book")[1].map { |item| item["pages_read"] }
  end

  def test_period_and_streak
    seed
    call("read", "book", "2026-11-07", "10", "A")
    call("read", "book", "2026-11-08", "35", "B")
    assert_equal 35, call("period", "2026-11-07", "2026-11-08")[1]["pages"]
    assert_equal 2, call("streak")[1]["longest"]
  end

  def test_terminal_period_preserves_page_deltas_and_does_not_save
    seed
    call("read", "book", "2026-11-06", "10", "Nota fictícia anterior")
    call("read", "book", "2026-11-07", "35", "Nota fictícia no período")
    call("read", "book", "2026-11-08", "35", "Nota fictícia sem avanço")
    before = File.binread(@path)
    entry = File.expand_path("../bin/diario.rb", __dir__)
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, entry, "period", @path,
                                           "2026-11-07", "2026-11-08")
    assert status.success?, stderr
    output = JSON.parse(stdout)
    assert_equal({ "2026-11-07" => 25, "2026-11-08" => 0 }, output["daily"])
    assert_equal([{ "id" => "book", "pages" => 25, "days" => 1 }], output["by_book"])
    assert_equal before, File.binread(@path)
  end

  def test_goal_report_and_estimate
    seed
    call("goal", "book", "10")
    call("read", "book", "2026-11-08", "20", "A")
    assert_equal 20, call("goal-report", "book", "2026-11-08")[1]["actual_pages"]
    assert_equal 8, call("estimate", "book", "2026-11-08")[1]["days"]
  end

  def test_estimate_uses_progress_on_requested_date_without_changing_the_file
    seed
    call("goal", "book", "10")
    call("read", "book", "2026-11-08", "20", "A")
    call("read", "book", "2026-11-09", "100", "B")
    before = File.binread(@path)

    code, estimate, error = call("estimate", "book", "2026-11-08")
    assert_equal 0, code, error
    assert_equal "goal", estimate["method"]
    assert_equal 8, estimate["days"]
    assert_equal "2026-11-16", estimate["date"]
    assert_equal "finished", call("estimate", "book", "2026-11-09")[1]["method"]
    assert_equal before, File.binread(@path)
  end

  def test_notes_search
    seed
    call("read", "book", "2026-11-08", "20", "Conceitos de Ruby")
    assert_equal 1, call("notes", "ruby")[1].length
    assert_empty call("notes", "nao")[1]
  end

  def test_monthly_summary
    seed
    call("read", "book", "2026-11-08", "20", "A")
    assert_equal({ "2026-11" => 20 }, call("monthly")[1])
  end

  def test_terminal_export_rejects_missing_source_then_recovers
    entry = File.expand_path("../bin/diario.rb", __dir__)

    %w[csv json].each do |format|
      destination = File.join(@directory, "out.#{format}")
      args = [RbConfig.ruby, entry, "export", @path, format, "books", destination]
      stdout, stderr, status = Open3.capture3(*args)
      assert_equal 2, status.exitstatus
      assert_empty stdout
      assert_match(/arquivo de origem inexistente/, stderr)
      refute File.exist?(destination)

      File.binwrite(destination, "destino fictício anterior")
      stdout, stderr, status = Open3.capture3(*args)
      assert_equal 2, status.exitstatus
      assert_empty stdout
      assert_match(/arquivo de origem inexistente/, stderr)
      assert_equal "destino fictício anterior".b, File.binread(destination)
    end
    refute File.exist?(@path)

    empty = File.join(@directory, "diario-vazio.json")
    File.write(empty, '{"books":[]}')
    destination = File.join(@directory, "vazio-exportado.json")
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, entry, "export", empty,
                                           "json", "books", destination)
    assert status.success?, stderr
    assert_equal destination, JSON.parse(stdout)["exported"]
    assert_empty JSON.parse(File.read(destination))
    assert_equal '{"books":[]}', File.read(empty)

    seed
    original = File.binread(@path)
    recovered = File.join(@directory, "diario-exportado.json")
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, entry, "export", @path,
                                           "json", "books", recovered)
    assert status.success?, stderr
    assert_equal recovered, JSON.parse(stdout)["exported"]
    assert_equal "book", JSON.parse(File.read(recovered)).first["id"]
    assert_equal original, File.binread(@path)
  end

  def test_terminal_export_filters_inclusive_dates_and_preserves_page_deltas
    seed
    call("add", "outro", "Outro livro", "100")
    call("read", "book", "2026-11-01", "20", "Antes")
    call("read", "book", "2026-11-02", "50", "No começo")
    call("read", "book", "2026-11-03", "60", "No fim")
    call("read", "book", "2026-11-04", "80", "Depois")
    call("read", "outro", "2026-11-02", "12", "Outro")
    before = File.binread(@path)
    entry = File.expand_path("../bin/diario.rb", __dir__)
    csv = File.join(@directory, "sessao.csv")
    _stdout, stderr, status = Open3.capture3(RbConfig.ruby, entry, "export", @path,
                                           "csv", "sessions", csv, "book",
                                           "--from", "2026-11-02", "--to", "2026-11-03")
    assert status.success?, stderr
    assert_equal [["book", "2026-11-02", "30"], ["book", "2026-11-03", "10"]],
                 CSV.read(csv, headers: true).map { |row| row.values_at("book_id", "date", "pages_read") }
    json = File.join(@directory, "dias.json")
    assert_equal 0, call("export", "json", "daily", json, "--to", "2026-11-02")[0]
    assert_equal({ "2026-11-01" => 20, "2026-11-02" => 42 }, JSON.parse(File.read(json)))
    assert_equal before, File.binread(@path)
  end

  def test_export_rejects_invalid_range_options_without_creating_file
    seed
    destination = File.join(@directory, "report.csv")
    before = File.binread(@path)
    [["--from"], ["--to", "2026-02-30"], ["--from", "2026-11-03", "--to", "2026-11-02"],
     ["--to", "2026-11-02", "--to", "2026-11-03"], ["--unknown", "2026-11-02"]].each do |flags|
      code, output, = call("export", "csv", "sessions", destination, *flags)
      assert_equal 2, code, flags.inspect
      assert_nil output
      refute File.exist?(destination)
    end
    assert_equal 2, call("export", "csv", "books", destination, "--from", "2026-11-03")[0]
    refute File.exist?(destination)
    assert_equal before, File.binread(@path)
  end

  def test_export_writes_csv_without_overwriting_state
    seed
    destination = File.join(@directory, "report.csv")
    code, report, = call("export", "csv", "books", destination)
    assert_equal 0, code
    assert_equal destination, report["exported"]
    assert_match(/book/, File.read(destination))
    assert_equal 1, call("list")[1].length
  end

  def test_export_rejects_overwriting_existing_destination
    seed
    destination = File.join(@directory, "report.csv")
    File.write(destination, "original")
    code, _, error = call("export", "csv", "books", destination)
    assert_equal 2, code
    assert_match(/existe/, error)
    assert_equal "original", File.read(destination)
  end

  def test_export_refuses_same_path_as_database
    seed
    code, _, error = call("export", "json", "books", @path)
    assert_equal 2, code
    assert_match(/diferente/, error)
    assert_equal 1, call("list")[1].length
  end

  def test_backup_creates_valid_copy
    seed
    destination = File.join(@directory, "backup.json")
    code, report, = call("backup", destination)
    assert_equal 0, code
    assert_equal destination, report["backup"]
    assert_equal ReadingDiary::Storage.load(@path), ReadingDiary::Storage.load(destination)
  end

  def test_backup_refuses_overwrite
    seed
    destination = File.join(@directory, "backup.json")
    call("backup", destination)
    code, _, error = call("backup", destination)
    assert_equal 2, code
    assert_match(/existe/, error)
  end

  def test_invalid_command_returns_error_without_writing
    code, _, error = call("unknown")
    assert_equal 2, code
    assert_match(/desconhecido/, error)
    refute File.exist?(@path)
  end

  def test_invalid_integer_returns_error_without_mutation
    seed
    code, _, error = call("read", "book", "2026-11-08", "abc", "A")
    assert_equal 2, code
    assert_match(/inteiro/, error)
    assert_equal 0, call("summary")[1][0]["current_page"]
  end

  def test_invalid_date_returns_error_without_mutation
    seed
    code, _, error = call("read", "book", "2026-02-30", "10", "A")
    assert_equal 2, code
    assert_match(/data invalida/, error)
    assert_equal 0, call("summary")[1][0]["sessions"]
  end

  def test_invalid_arguments_return_usage
    seed
    code, _, error = call("add", "book")
    assert_equal 2, code
    assert_match(/Uso:/, error)
  end
  def test_export_without_notes_keeps_metrics_and_does_not_edit_the_diary
    seed
    assert_equal 0, call("read", "book", "2027-01-02", "12", "Nota fictícia privada").first
    before = File.binread(@path)
    rows = nil
    %w[csv json].each do |format|
      destination = File.join(@directory, "sem-notas.#{format}")
      stdout, stderr, status = Open3.capture3(RbConfig.ruby, "bin/diario.rb", "export", @path,
        format, "sessions", destination, "book", "--no-notes", "--from", "2027-01-02")
      assert status.success?, "#{stdout} #{stderr}"
      content = File.read(destination, encoding: "UTF-8")
      refute_includes content, "Nota fictícia privada"
      rows = format == "json" ? JSON.parse(content) : CSV.parse(content, headers: true).map(&:to_h)
      assert_equal %w[book_id date page pages_read], rows.first.keys
      assert_equal "12", rows.first.fetch("pages_read").to_s
    end
    destination = File.join(@directory, "bad.json")
    assert_equal 2, call("export", "json", "books", destination, "--no-notes").first
    refute File.exist?(destination)
    assert_equal 2, call("export", "json", "sessions", destination, "--no-notes", "--no-notes").first
    refute File.exist?(destination)
    assert_equal 2, call("export", "json", "sessions", destination, "--from", "--no-notes", "2027-01-02").first
    refute File.exist?(destination)
    assert_equal before, File.binread(@path)
  end

  def test_history_date_options_keep_true_page_deltas_and_do_not_write
    seed
    assert_equal 0, call("read", "book", "2027-01-01", "7", "Fora").first
    assert_equal 0, call("read", "book", "2027-01-02", "12", "Dentro").first
    assert_equal 0, call("read", "book", "2027-01-03", "18", "Fim").first
    before = File.binread(@path)
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "bin/diario.rb", "history", @path,
      "book", "--from", "2027-01-02", "--to", "2027-01-03")
    assert status.success?, stderr
    entries = JSON.parse(stdout)
    assert_equal ["2027-01-02", "2027-01-03"], entries.map { |entry| entry.fetch("date") }
    assert_equal [5, 6], entries.map { |entry| entry.fetch("pages_read") }
    assert_equal 2, call("history", "--to", "2027-01-02")[1].size
    assert_equal 3, call("history", "book")[1].size
    assert_equal [], call("history", "--from", "2027-01-04")[1]
    [
      ["--from"], ["--from", "--to", "2027-01-03"],
      ["--from", "2027-01-01", "--from", "2027-01-02"],
      ["--from", "2027-01-03", "--to", "2027-01-02"]
    ].each do |flags|
      code, output, error = call("history", *flags)
      assert_equal 2, code
      assert_nil output
      refute_empty error
    end
    assert_equal before, File.binread(@path)
  end

end
