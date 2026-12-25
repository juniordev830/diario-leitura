# frozen_string_literal: true

require "json"
require "tempfile"
require "fileutils"
require_relative "catalog"

module ReadingDiary
  module Storage
    MAX_BYTES = 10 * 1024 * 1024
    class StrictObject < Hash
      def []=(key, value)
        raise JSON::ParserError, "campo JSON duplicado" if key?(key)
        super
      end
    end
    private_constant :StrictObject
    # NONBLOCK avoids waiting on a FIFO replaced after the preflight.
    # NOFOLLOW is available on POSIX and prevents final-component symlink races.
    SAFE_OPEN = File::NONBLOCK | (File.const_defined?(:NOFOLLOW) ? File::NOFOLLOW : 0)
    module_function

    def ordinary_json(value)
      case value
      when Hash then value.transform_values { |child| ordinary_json(child) }
      when Array then value.map { |child| ordinary_json(child) }
      else value
      end
    end
    private_class_method :ordinary_json

    def load(path, allow_missing: true)
      read_snapshot(path, allow_missing: allow_missing).first
    end

    def read_snapshot(path, allow_missing:)
      check_path!(path)
      unless File.exist?(path)
        raise ReadingDiary::Error, "arquivo de origem inexistente" unless allow_missing
        return [ReadingDiary.empty, nil]
      end
      payload = File.open(path, File::RDONLY | SAFE_OPEN) do |file|
        raise ReadingDiary::Error, "arquivo regular obrigatorio" unless file.stat.file?
        file.binmode
        file.read(MAX_BYTES + 1) || ""
      end
      raise ReadingDiary::Error, "arquivo muito grande" if payload.bytesize > MAX_BYTES
      text = payload.dup.force_encoding(Encoding::UTF_8)
      raise ReadingDiary::Error, "arquivo JSON corrompido ou invalido" unless text.valid_encoding?
      data = JSON.parse(text, object_class: StrictObject)
      [ReadingDiary.validate!(ordinary_json(data)), payload]
    rescue JSON::ParserError, Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
      raise ReadingDiary::Error, "arquivo JSON corrompido ou invalido"
    rescue Errno::EACCES, Errno::EISDIR, Errno::ENOTDIR, Errno::ELOOP, Errno::ENOENT => error
      raise ReadingDiary::Error, "nao foi possivel ler arquivo: #{error.class}"
    end

    private_class_method :read_snapshot

    def save(path, state)
      ReadingDiary.validate!(state)
      check_path!(path)
      parent = File.dirname(File.expand_path(path))
      raise ReadingDiary::Error, "diretorio de destino inexistente" unless File.directory?(parent)
      serialized = JSON.pretty_generate(state) + "\n"
      raise ReadingDiary::Error, "arquivo muito grande" if serialized.bytesize > MAX_BYTES
      temporary = nil
      begin
        temporary = Tempfile.create([".diario-", ".tmp"], parent)
        temporary.write(serialized)
        temporary.flush
        temporary.fsync
        temporary.close
        check_path!(path)
        File.rename(temporary.path, path)
        sync_directory(parent)
      ensure
        if temporary
          temporary.close unless temporary.closed?
          File.delete(temporary.path) if File.exist?(temporary.path)
        end
      end
      true
    rescue Errno::EACCES, Errno::ENOSPC, Errno::EROFS, Errno::EISDIR => error
      raise ReadingDiary::Error, "nao foi possivel salvar: #{error.class}"
    end

    def transaction(path)
      raise ReadingDiary::Error, "bloco obrigatorio" unless block_given?
      check_path!(path)
      lock_path = "#{path}.lock"
      check_path!(lock_path)
      parent = File.dirname(File.expand_path(path))
      raise ReadingDiary::Error, "diretorio de destino inexistente" unless File.directory?(parent)
      File.open(lock_path, File::RDWR | File::CREAT | SAFE_OPEN, 0o600) do |lock|
        raise ReadingDiary::Error, "arquivo de trava invalido" unless lock.stat.file?
        raise ReadingDiary::Error, "nao foi possivel obter trava" unless lock.flock(File::LOCK_EX)
        state = load(path)
        result = yield(state)
        save(path, state)
        result
      ensure
        lock.flock(File::LOCK_UN) if lock.stat.file?
      end
    rescue Errno::EACCES, Errno::EROFS, Errno::ELOOP => error
      raise ReadingDiary::Error, "nao foi possivel obter trava: #{error.class}"
    end

    def backup(path, destination)
      _, payload = read_snapshot(path, allow_missing: false)
      check_path!(destination)
      raise ReadingDiary::Error, "backup ja existe" if File.exist?(destination)
      parent = File.dirname(File.expand_path(destination))
      raise ReadingDiary::Error, "diretorio de destino inexistente" unless File.directory?(parent)
      created = false
      begin
        File.open(destination, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
          created = true
          file.binmode
          file.write(payload)
          file.flush
          file.fsync
        end
        sync_directory(parent)
      rescue StandardError
        File.delete(destination) if created && File.file?(destination)
        raise
      end
      destination
    rescue Errno::EEXIST
      raise ReadingDiary::Error, "backup ja existe"
    rescue Errno::EACCES, Errno::ENOSPC, Errno::EROFS => error
      raise ReadingDiary::Error, "falha ao criar backup: #{error.class}"
    end

    def check_path!(path)
      raise ReadingDiary::Error, "caminho invalido" unless path.is_a?(String) && !path.empty? && !path.include?("\0")
      raise ReadingDiary::Error, "links simbolicos nao sao permitidos" if File.symlink?(path)
      raise ReadingDiary::Error, "caminho aponta para diretorio" if File.directory?(path)
      raise ReadingDiary::Error, "arquivo regular obrigatorio" if File.exist?(path) && !File.file?(path)
      true
    end

    def sync_directory(path)
      File.open(path, File::RDONLY) { |directory| directory.fsync }
    rescue Errno::EINVAL, Errno::EBADF, Errno::EISDIR
      # Alguns sistemas nao permitem fsync em diretorios.
      nil
    end
  end
end
