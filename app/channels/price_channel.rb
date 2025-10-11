class PriceChannel < ApplicationCable::Channel
  def subscribed
    # Subscribe to general prices stream
    stream_from "prices"
    
    # If a specific symbol is requested, subscribe to that too
    if params[:symbol].present?
      symbol = params[:symbol].upcase
      stream_from "prices:#{symbol}"
    end
  end

  def unsubscribed
    # Any cleanup needed when channel is unsubscribed
  end

  def follow(data)
    # Allow client to dynamically subscribe to specific symbols
    symbol = data['symbol']&.upcase
    
    if symbol.present?
      stream_from "prices:#{symbol}"
    end
  end
end

