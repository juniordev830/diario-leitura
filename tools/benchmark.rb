# frozen_string_literal: true
require_relative "../lib/reading_diary/export"

[10, 1000, 5000].each do |count|
  state = {"books" => Array.new(count) do |index|
    {"id" => "b#{index}", "title" => "Livro fictício", "pages" => 120,
     "current_page" => 30, "sessions" => [{"date" => "2026-12-01", "page" => 30, "note" => ""}]}
  end}
  times = 4.times.map do
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    csv = ReadingDiary::Export.export(state, format: "csv", scope: "books")
    raise "incomplete report" unless csv.lines.size == count + 1
    (Process.clock_gettime(Process::CLOCK_MONOTONIC) - start) * 1000
  end
  puts format("%d livros: %.3f ms", count, times.drop(1).sort[1])
end
