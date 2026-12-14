# frozen_string_literal: true

require "date"
require_relative "catalog"

module ReadingDiary
  def self.daily_pages_for(book)
    previous = 0
    days = Hash.new(0)
    book.fetch("sessions").each do |session|
      gained = session.fetch("page") - previous
      days[session.fetch("date")] += gained
      previous = session.fetch("page")
    end
    days.sort.to_h
  end

  def self.daily_pages(state, from: nil, to: nil)
    validate_range!(from, to)
    totals = Hash.new(0)
    books(state).each do |book|
      daily_pages_for(book).each do |date, pages|
        next if from && date < from
        next if to && date > to
        totals[date] += pages
      end
    end
    totals.sort.to_h
  end

  def self.validate_range!(from, to)
    [from, to].compact.each do |date|
      begin
        raise Error, "data invalida" unless date.is_a?(String) && Date.iso8601(date).iso8601 == date
      rescue Date::Error, TypeError
        raise Error, "data invalida"
      end
    end
    raise Error, "intervalo invertido" if from && to && from > to
    true
  end

  def self.book_report(state, id:, as_of: nil)
    validate_range!(nil, as_of)
    book = find_book(state, id)
    if as_of
      sessions = book.fetch("sessions").take_while { |session| session.fetch("date") <= as_of }
      page = sessions.last&.fetch("page") || 0
      book = book.merge("sessions" => sessions, "current_page" => page)
    end
    report_for_book(book, daily_pages_for(book))
  end

  # Preserve catalog order without looking up each book again by identifier.
  def self.book_reports(state)
    books(state).map { |book| report_for_book(book, daily_pages_for(book)) }
  end

  def self.report_for_book(book, daily)
    remaining = book["pages"] - book["current_page"]
    active_days = daily.count { |_, pages| pages.positive? }
    average = active_days.zero? ? 0.0 : (book["current_page"].to_f / active_days).round(2)
    {
      "id" => book["id"],
      "title" => book["title"],
      "total_pages" => book["pages"],
      "read_pages" => book["current_page"],
      "remaining_pages" => remaining,
      "completion_percent" => (100.0 * book["current_page"] / book["pages"]).round(2),
      "sessions" => book["sessions"].length,
      "active_days" => active_days,
      "average_pages_per_active_day" => average,
      "last_read" => book["sessions"].last&.fetch("date"),
      "goal_pages_per_day" => book["goal"],
      "tags" => book.fetch("tags", []),
      "status" => remaining.zero? ? "finished" : (book["current_page"].zero? ? "unread" : "reading")
    }
  end

  private_class_method :report_for_book

  def self.overview(state)
    validate!(state)
    totals = Hash.new(0)
    reports = books(state).map do |book|
      days = daily_pages_for(book)
      days.each { |date, pages| totals[date] += pages }
      report_for_book(book, days)
    end
    daily = totals.sort.to_h
    {
      "books" => reports.length,
      "unread" => reports.count { |book| book["status"] == "unread" },
      "reading" => reports.count { |book| book["status"] == "reading" },
      "finished" => reports.count { |book| book["status"] == "finished" },
      "pages_read" => reports.sum { |book| book["read_pages"] },
      "pages_total" => reports.sum { |book| book["total_pages"] },
      "sessions" => reports.sum { |book| book["sessions"] },
      "active_days" => daily.count { |_, pages| pages.positive? },
      "most_recent_activity" => daily.keys.last,
      "streak" => reading_streak(daily),
      "books_by_progress" => reports.sort_by { |book| [-book["completion_percent"], book["id"]] }
    }
  end

  def self.reading_streak(daily)
    active = daily.select { |_, pages| pages.positive? }.keys
    return { "longest" => 0, "last" => 0, "ended_on" => nil } if active.empty?
    longest = 1
    run = 1
    active.each_cons(2) do |previous, current|
      run = (Date.iso8601(current) - Date.iso8601(previous)).to_i == 1 ? run + 1 : 1
      longest = [longest, run].max
    end
    { "longest" => longest, "last" => run, "ended_on" => active.last }
  end

  def self.period_report(state, from:, to:)
    validate_range!(from, to)
    raise Error, "periodo exige datas inicial e final" unless from && to
    daily_totals = Hash.new(0)
    by_book = books(state).map do |book|
      pages = 0
      active_days = 0
      daily_pages_for(book).each do |date, count|
        next if date < from || date > to
        daily_totals[date] += count
        pages += count
        active_days += 1 if count.positive?
      end
      { "id" => book["id"], "pages" => pages, "days" => active_days }
    end
    days = daily_totals.sort.to_h
    calendar_days = (Date.iso8601(to) - Date.iso8601(from)).to_i + 1
    total_pages = days.values.sum
    {
      "from" => from,
      "to" => to,
      "days" => calendar_days,
      "pages" => total_pages,
      "active_days" => days.count { |_, count| count.positive? },
      "average_pages_per_calendar_day" => (total_pages.to_f / calendar_days).round(2),
      "by_book" => by_book,
      "daily" => days
    }
  end

  def self.goal_report(state, id:, on:)
    validate_range!(on, on)
    book = find_book(state, id)
    goal = book["goal"]
    raise Error, "meta diaria nao configurada" unless goal
    date = Date.iso8601(on)
    from = (date - 6).iso8601
    last_week = daily_pages_for(book).select { |day, _| day >= from && day <= on }
    total = last_week.values.sum
    expected = goal * 7
    {
      "id" => id, "from" => from, "to" => on,
      "goal_per_day" => goal, "target_pages" => expected,
      "actual_pages" => total,
      "difference" => total - expected,
      "achieved" => total >= expected,
      "active_days" => last_week.count { |_, count| count.positive? },
      "today_pages" => last_week.fetch(on, 0)
    }
  end

  def self.estimate_finish(state, id:, on:)
    validate_range!(on, on)
    book = find_book(state, id)
    last_session = book.fetch("sessions").reverse_each.find { |session| session.fetch("date") <= on }
    progress = last_session&.fetch("page") || 0
    remaining = book.fetch("pages") - progress
    return { "id" => id, "days" => 0, "date" => on, "method" => "finished" } if remaining.zero?
    goal = book["goal"]
    if goal
      days = (remaining + goal - 1).div(goal)
      return { "id" => id, "days" => days, "date" => (Date.iso8601(on) + days).iso8601, "method" => "goal" }
    end
    recent_start = (Date.iso8601(on) - 29).iso8601
    recent = daily_pages_for(book).select { |date, _| date >= recent_start && date <= on }
    recent_pages = recent.values.sum
    return { "id" => id, "days" => nil, "date" => nil, "method" => "insufficient_activity" } if recent_pages.zero?
    # Exact ceiling of remaining / (recent_pages / 30), without float roundoff.
    days = (remaining * 30 + recent_pages - 1).div(recent_pages)
    { "id" => id, "days" => days, "date" => (Date.iso8601(on) + days).iso8601, "method" => "recent_30_days" }
  end

  def self.history(state, id: nil, from: nil, to: nil)
    validate_range!(from, to)
    source = id ? [find_book(state, id)] : books(state)
    source.flat_map do |book|
      previous = 0
      book["sessions"].filter_map do |session|
        pages = session["page"] - previous
        previous = session["page"]
        next if from && session["date"] < from
        next if to && session["date"] > to
        { "book_id" => book["id"], "date" => session["date"], "page" => session["page"],
          "pages_read" => pages, "note" => session["note"] }
      end
    end.sort_by { |entry| [entry["date"], entry["book_id"], entry["page"]] }
  end

  def self.weekly_pages(state, from: nil, to: nil)
    daily_pages(state, from: from, to: to).each_with_object(Hash.new(0)) do |(date, pages), weeks|
      day = Date.iso8601(date)
      monday = day - (day.cwday - 1)
      weeks[monday.iso8601] += pages
    end.sort.to_h
  end

  def self.monthly_pages(state, from: nil, to: nil)
    daily_pages(state, from: from, to: to).each_with_object(Hash.new(0)) do |(date, pages), months|
      months[date[0, 7]] += pages
    end.sort.to_h
  end
end
