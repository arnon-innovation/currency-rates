module CurrencyRates
  # Keeps the data in one JSON file that several processes on a machine can share.
  # The folder must exist. A `.lock` file is created next to the data file.
  class FileStore
    def initialize(path)
      @path = path.to_s
    end

    def read
      state = JSON.parse(File.read(@path, encoding: "UTF-8"))
      raise StoreError, "#{@path} does not hold rates" unless state.is_a?(Hash)

      state
    rescue Errno::ENOENT
      nil
    rescue JSON::ParserError
      raise StoreError, "#{@path} is not valid JSON"
    end

    def update
      File.open("#{@path}.lock", File::RDWR | File::CREAT) do |lock|
        lock.flock(File::LOCK_EX)
        yield(read).tap { |state| write(state) }
      end
    end

    private

    # Written aside and renamed, so a reader never sees half a file.
    def write(state)
      temporary = "#{@path}.tmp"
      File.open(temporary, "w") do |file|
        file.write(JSON.pretty_generate(state))
        file.fsync
      end
      File.rename(temporary, @path)
    end
  end
end
