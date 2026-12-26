module CurrencyRates
  # Keeps the data in this process only. For tests and trying things out.
  #
  # A store is any object with these two methods. The state is a Hash of plain JSON values.
  class MemoryStore
    def initialize
      @mutex = Mutex.new
    end

    # The state, or nil when nothing has been stored.
    def read = @state

    # Yields the current state and stores what the block returns, one caller at a time.
    # Stores nothing if the block raises.
    def update
      @mutex.synchronize { @state = yield(@state) }
    end
  end
end
