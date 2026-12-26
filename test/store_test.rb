require "test_helper"

class StoreTest < Minitest::Test
  include Helpers

  def in_folder = Dir.mktmpdir { |dir| yield File.join(dir, "rates.json") }

  def test_rates_survive_in_the_file
    in_folder do |path|
      client = build_client(store: CurrencyRates::FileStore.new(path))
      refresh_with(client, feed({ "THB" => "30" }))
      refresh_with(client, feed({ "THB" => "36" }))

      again = CurrencyRates::Client.new(store: CurrencyRates::FileStore.new(path), source: @source, clock: -> { @now })
      assert_equal client.rate("EUR", "VND"), again.rate("EUR", "VND")
      assert_equal client.held, again.held
      again.approve("THB", units_per_usd: "36")
      assert_equal BigDecimal("36"), client.rate("USD", "THB").value
      refute_path_exists "#{path}.tmp"
    end
  end

  def test_a_damaged_file_is_an_error_not_an_empty_store
    in_folder do |path|
      ["{", "", "[]"].each do |content|
        File.write(path, content)
        assert_raises(CurrencyRates::StoreError, content.inspect) { CurrencyRates::FileStore.new(path).read }
      end
    end
  end

  def test_a_failing_update_changes_nothing
    in_folder do |path|
      [CurrencyRates::MemoryStore.new, CurrencyRates::FileStore.new(path)].each do |store|
        assert_nil store.read
        store.update { { "n" => 1 } }
        assert_raises(RuntimeError) { store.update { raise "no" } }
        assert_equal({ "n" => 1 }, store.read)
      end
    end
  end

  def test_processes_do_not_overwrite_each_other
    skip "needs fork" unless Process.respond_to?(:fork)
    in_folder do |path|
      pids = Array.new(4) do
        fork do
          store = CurrencyRates::FileStore.new(path)
          25.times { store.update { |s| { "n" => (s ? s["n"] : 0) + 1 } } }
          exit!(0)
        end
      end
      pids.each { |pid| assert Process.wait2(pid).last.success? }
      assert_equal 100, CurrencyRates::FileStore.new(path).read["n"]
    end
  end
end
