class BinancePriceStreamWorker
  include Sidekiq::Worker

  sidekiq_options retry: false, queue: :websocket

  class << self
    def ensure_running
      return if running?

      perform_async
    end

    def running?
      queue_name = get_sidekiq_options["queue"] || "default"
      queue = Sidekiq::Queue.new(queue_name)
      return true if queue.any? { |job| job.klass == name }

      Sidekiq::Workers.new.any? do |_process_id, _thread_id, work|
        work.dig("payload", "class") == name
      end
    end
  end

  def perform
    stream = BinancePriceStream.new

    begin
      stream.run
    rescue Sidekiq::Shutdown
      Rails.logger.info "BinancePriceStreamWorker shutting down"
    rescue => e
      Rails.logger.error "BinancePriceStreamWorker error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      raise
    ensure
      stream.stop
    end
  end
end
