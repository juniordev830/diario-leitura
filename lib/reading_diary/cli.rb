# frozen_string_literal: true

require "json"
require_relative "export"

module ReadingDiary
  module CLI
    module_function

    SEARCH_USAGE = "search TEXTO [--tag ETIQUETA] [--status unread|reading|finished]"
    SEARCH_FLAGS = { "--tag" => :tag, "--status" => :status }.freeze
    EXPORT_USAGE = "export FORMATO ESCOPO DESTINO [ID] [--from DATA] [--to DATA] [--no-notes]"
    DATE_FLAGS = { "--from" => :from, "--to" => :to }.freeze

    HELP = <<~TEXT
      Uso: ruby bin/diario.rb COMANDO arquivo.json [argumentos]
        add arquivo ID TITULO TOTAL_PAGINAS
        read arquivo ID AAAA-MM-DD PAGINA_ATUAL NOTA
        summary arquivo
        list arquivo
        search arquivo TEXTO [--tag ETIQUETA] [--status unread|reading|finished]
        rename arquivo ID NOVO_TITULO
        tag arquivo ID etiqueta1,etiqueta2
        goal arquivo ID PAGINAS_POR_DIA|off
        undo arquivo ID
        remove arquivo ID CONFIRM
        stats arquivo
        book arquivo ID [--as-of AAAA-MM-DD]
        history arquivo [ID] [--from DATA] [--to DATA]
        period arquivo DATA_INICIAL DATA_FINAL
        streak arquivo [DATA_INICIAL DATA_FINAL]
        goal-report arquivo ID DATA
        estimate arquivo ID DATA
        notes arquivo TEXTO [ID] [--from DATA] [--to DATA]
        weekly arquivo [DATA_INICIAL DATA_FINAL]
        monthly arquivo [DATA_INICIAL DATA_FINAL | opções: --book ID --from DATA --to DATA]
        export arquivo csv|json books|sessions|daily destino [ID] [--from DATA] [--to DATA] [--no-notes]
        backup arquivo destino.json
    TEXT

    def run(argv, out: $stdout, err: $stderr)
      command, path, *args = argv
      if %w[help --help -h].include?(command)
        out.puts HELP
        return 0
      end
      raise ReadingDiary::Error, HELP unless command && path
      result = dispatch(command, path, args)
      out.puts JSON.pretty_generate(result) unless result == :silent
      0
    rescue ReadingDiary::Error, ArgumentError, JSON::ParserError, SystemCallError => error
      err.puts "Erro: #{error.message}"
      2
    end

    def dispatch(command, path, args)
      case command
      when "add"
        expect!(args, 3, "add ID TITULO TOTAL_PAGINAS")
        mutate(path) { |state| ReadingDiary.add_book(state, id: args[0], title: args[1], pages: number!(args[2])) }
      when "read"
        expect!(args, 4, "read ID DATA PAGINA NOTA")
        mutate(path) do |state|
          ReadingDiary.add_session(state, id: args[0], date: args[1], page: number!(args[2]), note: args[3])
        end
      when "rename"
        expect!(args, 2, "rename ID NOVO_TITULO")
        mutate(path) { |state| ReadingDiary.rename_book(state, id: args[0], title: args[1]) }
      when "tag"
        expect!(args, 2, "tag ID etiqueta1,etiqueta2")
        mutate(path) { |state| ReadingDiary.set_tags(state, id: args[0], tags: args[1].empty? ? [] : args[1].split(",", -1)) }
      when "goal"
        expect!(args, 2, "goal ID PAGINAS|off")
        target = args[1] == "off" ? nil : number!(args[1])
        mutate(path) { |state| ReadingDiary.set_goal(state, id: args[0], pages_per_day: target) }
      when "undo"
        expect!(args, 1, "undo ID")
        mutate(path) { |state| ReadingDiary.undo_last_session(state, id: args[0]) }
      when "remove"
        expect!(args, 2, "remove ID CONFIRM")
        raise ReadingDiary::Error, "remocao exige CONFIRM" unless args[1] == "CONFIRM"
        mutate(path) { |state| ReadingDiary.remove_book(state, id: args[0]) }
      when "summary"
        expect!(args, 0, "summary")
        ReadingDiary.summary(ReadingDiary::Storage.load(path))
      when "list"
        expect!(args, 0, "list")
        ReadingDiary.search_books(ReadingDiary::Storage.load(path)).map { |book| { "id" => book["id"], "title" => book["title"] } }
      when "search"
        query, *flags = args
        raise ReadingDiary::Error, "Uso: #{SEARCH_USAGE}" unless query && flags.length.even?

        filters = {}
        flags.each_slice(2) do |name, value|
          key = SEARCH_FLAGS[name]
          raise ReadingDiary::Error, "Uso: #{SEARCH_USAGE}" unless key && !filters.key?(key)
          filters[key] = value
        end
        ReadingDiary.search_books(ReadingDiary::Storage.load(path), query: query, **filters).map do |book|
          { "id" => book["id"], "title" => book["title"], "tags" => book.fetch("tags", []) }
        end
      when "stats"
        expect!(args, 0, "stats")
        ReadingDiary.overview(ReadingDiary::Storage.load(path))
      when "book"
        unless args.length == 1 || (args.length == 3 && args[1] == "--as-of")
          raise ReadingDiary::Error, "Uso: book ID [--as-of AAAA-MM-DD]"
        end
        ReadingDiary.book_report(ReadingDiary::Storage.load(path), id: args[0], as_of: args[2])
      when "history"
        id, filters = parse_date_filters(args, "history [ID] [--from DATA] [--to DATA]")
        ReadingDiary.history(ReadingDiary::Storage.load(path), id: id, **filters)
      when "period"
        expect!(args, 2, "period DATA_INICIAL DATA_FINAL")
        ReadingDiary.period_report(ReadingDiary::Storage.load(path), from: args[0], to: args[1])
      when "streak"
        unless [0, 2].include?(args.length)
          raise ReadingDiary::Error, "Uso: streak [DATA_INICIAL DATA_FINAL]"
        end
        pages = ReadingDiary.daily_pages(ReadingDiary::Storage.load(path), from: args[0], to: args[1])
        ReadingDiary.reading_streak(pages)
      when "goal-report"
        expect!(args, 2, "goal-report ID DATA")
        ReadingDiary.goal_report(ReadingDiary::Storage.load(path), id: args[0], on: args[1])
      when "estimate"
        expect!(args, 2, "estimate ID DATA")
        ReadingDiary.estimate_finish(ReadingDiary::Storage.load(path), id: args[0], on: args[1])
      when "notes"
        usage = "notes TEXTO [ID] [--from DATA] [--to DATA]"
        raise ReadingDiary::Error, "Uso: #{usage}" if args.empty?
        query, *flags = args
        id, filters = parse_date_filters(flags, usage)
        ReadingDiary.search_notes(ReadingDiary::Storage.load(path), query: query, id: id, **filters)
      when "weekly"
        unless [0, 2].include?(args.length)
          raise ReadingDiary::Error, "Uso: weekly [DATA_INICIAL DATA_FINAL]"
        end
        ReadingDiary.weekly_pages(ReadingDiary::Storage.load(path), from: args[0], to: args[1])
      when "monthly"
        usage = "monthly [DATA_INICIAL DATA_FINAL | --book ID --from DATA --to DATA]"
        if args.any? { |arg| arg.start_with?("--") }
          keys = DATE_FLAGS.merge("--book" => :id)
          filters = {}
          args.each_slice(2) do |name, value|
            key = keys[name]
            unless key && value && !value.start_with?("--") && !filters.key?(key)
              raise ReadingDiary::Error, "Uso: #{usage}"
            end
            filters[key] = value
          end
        else
          raise ReadingDiary::Error, "Uso: #{usage}" unless [0, 2].include?(args.length)
          filters = { from: args[0], to: args[1] }
        end
        ReadingDiary.monthly_pages(ReadingDiary::Storage.load(path), **filters)
      when "export"
        format, scope, destination, *flags = args
        raise ReadingDiary::Error, "Uso: #{EXPORT_USAGE}" unless destination

        id = flags.shift if flags.first && !flags.first.start_with?("--")
        no_notes = false
        filters = {}
        until flags.empty?
          name = flags.shift
          if name == "--no-notes"
            if no_notes || scope != "sessions"
              raise ReadingDiary::Error, "--no-notes só pode ser informado uma vez e exige sessions"
            end
            no_notes = true
            next
          end

          key = DATE_FLAGS[name]
          value = flags.shift
          raise ReadingDiary::Error, "Uso: #{EXPORT_USAGE}" unless key && value && !filters.key?(key)

          filters[key] = value
        end
        state = ReadingDiary::Storage.load(path, allow_missing: false)
        raise ReadingDiary::Error, "destino deve ser diferente da origem" if File.expand_path(path) == File.expand_path(destination)
        payload = ReadingDiary::Export.export(state, format: format, scope: scope, id: id, include_notes: !no_notes, **filters)
        ReadingDiary::Export.write_new_file(destination, payload)
        { "exported" => destination, "bytes" => payload.bytesize }
      when "backup"
        expect!(args, 1, "backup DESTINO")
        raise ReadingDiary::Error, "destino deve ser diferente da origem" if File.expand_path(path) == File.expand_path(args[0])
        { "backup" => ReadingDiary::Storage.backup(path, args[0]) }
      else
        raise ReadingDiary::Error, "comando desconhecido: #{command}\n#{HELP}"
      end
    end

    def parse_date_filters(args, usage)
      flags = args.dup
      id = flags.shift if flags.first && !DATE_FLAGS.key?(flags.first)
      filters = {}
      flags.each_slice(2) do |name, value|
        key = DATE_FLAGS[name]
        unless key && value && !value.start_with?("--") && !filters.key?(key)
          raise ReadingDiary::Error, "Uso: #{usage}"
        end
        filters[key] = value
      end
      [id, filters]
    end

    def mutate(path)
      ReadingDiary::Storage.transaction(path) { |state| yield(state) }
    end

    def number!(value)
      Integer(value, 10)
    rescue ArgumentError, TypeError
      raise ReadingDiary::Error, "numero inteiro invalido"
    end

    def expect!(args, count, usage)
      raise ReadingDiary::Error, "Uso: #{usage}" unless args.length == count
    end

    def expect_between!(args, min, max, usage)
      raise ReadingDiary::Error, "Uso: #{usage}" unless args.length.between?(min, max)
    end
  end
end
